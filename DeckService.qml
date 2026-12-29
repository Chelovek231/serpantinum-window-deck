pragma ComponentBehavior: Bound
import QtQuick
import "DeckUtil.js" as Util

Item {
    id: root
    visible: false

    property var plugin: null
    readonly property var _settings: plugin ? plugin.settings : null
    readonly property bool hasCompositorPerm: !!(plugin && plugin.permissions && plugin.permissions.has("compositor"))
    readonly property bool hasExecPerm: !!(plugin && plugin.permissions && plugin.permissions.has("exec"))
    readonly property var comp: hasCompositorPerm && plugin ? plugin.compositor : null

    readonly property bool closeOnFocus: {
        let s = _settings;
        if (s && s.closeOnFocus !== undefined) return Boolean(s.closeOnFocus);
        return plugin ? Boolean(plugin.setting("closeOnFocus", true)) : true;
    }
    readonly property bool showMetrics: {
        let s = _settings;
        if (s && s.showMetrics !== undefined) return Boolean(s.showMetrics);
        return plugin ? Boolean(plugin.setting("showMetrics", true)) : true;
    }
    readonly property int refreshMs: {
        let s = _settings;
        let raw = (s && s.refreshMs !== undefined) ? s.refreshMs : (plugin ? plugin.setting("refreshMs", 1500) : 1500);
        let n = Number(raw);
        return isFinite(n) ? Math.max(500, Math.min(5000, Math.round(n))) : 1500;
    }
    readonly property bool showBarTitle: {
        let s = _settings;
        if (s && s.showBarTitle !== undefined) return Boolean(s.showBarTitle);
        return plugin ? Boolean(plugin.setting("showBarTitle", true)) : true;
    }

    readonly property string compositorName: comp ? String(comp.name || "") : ""
    readonly property string backendKind: {
        let n = compositorName.toLowerCase();
        if (n.indexOf("hypr") >= 0) return "hyprland";
        if (n.indexOf("niri") >= 0) return "niri";
        if (n.indexOf("sway") >= 0 || n.indexOf("i3") >= 0) return "sway";
        return "generic";
    }
    readonly property bool richControlsAvailable: hasCompositorPerm && hasExecPerm && (backendKind === "hyprland" || backendKind === "niri" || backendKind === "sway")
    readonly property bool supportsPin: richControlsAvailable && (backendKind === "hyprland" || backendKind === "sway")
    readonly property bool supportsCenterAndResize: richControlsAvailable && (backendKind === "hyprland" || backendKind === "sway")
    readonly property bool supportsForceKill: richControlsAvailable && backendKind === "hyprland"

    property int subscribers: 0
    property bool busy: false
    property var _rawRichWindows: []
    property bool _hasRichData: false
    property var _monitors: []
    property var _psMap: ({})
    property bool _backendBusy: false
    property bool _psBusy: false
    property bool _monitorsLoaded: false
    property string _hyprDispatchMode: ""

    function _hyprDispatch(luaExpr, legacyCmd, legacyArg, cb) {
        if (!plugin || !hasExecPerm) return;
        let runLegacy = function() {
            let argv = (legacyArg !== undefined && legacyArg !== "")
                ? ["hyprctl", "dispatch", legacyCmd, String(legacyArg)]
                : ["hyprctl", "dispatch", legacyCmd];
            plugin.exec(argv, function(code, out) {
                if (cb) cb(code === 0, out);
            }, { timeout: 2500 });
        };
        if (_hyprDispatchMode === "legacy") {
            runLegacy();
            return;
        }
        plugin.exec(["hyprctl", "dispatch", luaExpr], function(code, out, err) {
            let text = String(out || "") + " " + String(err || "");
            if (_hyprDispatchMode === "" && /Invalid dispatcher/i.test(text)) {
                _hyprDispatchMode = "legacy";
                runLegacy();
                return;
            }
            if (code === 0 && !/error:/i.test(text)) {
                _hyprDispatchMode = "lua";
            }
            if (cb) cb(code === 0 && !/error:/i.test(text), out);
        }, { timeout: 2500 });
    }

    readonly property var baseWindows: comp && Array.isArray(comp.windows) ? comp.windows : []
    readonly property int activeWorkspaceIndex: comp ? Number(comp.activeWorkspace) : 0
    readonly property int activeWorkspaceId: activeWorkspaceIndex >= 0 ? activeWorkspaceIndex + 1 : 1

    // When popup/widget subscribers are active, use enriched compositor data (geometry/floating/RAM/CPU).
    // When idle (subscribers === 0, e.g. only BarDeck is visible), always use live event-driven
    // plugin.compositor.windows so the bar updates immediately on workspace/focus switches at 0% CPU.
    readonly property var windows: {
        if (!hasCompositorPerm) return [];
        let src = (subscribers > 0 && _hasRichData && hasExecPerm)
            ? _rawRichWindows
            : Util.normalizeGeneric(baseWindows, compositorName);
        return Util.attachMetrics(src, (subscribers > 0 && showMetrics && hasExecPerm) ? _psMap : ({}));
    }

    readonly property var focusedWindow: {
        let list = windows;
        for (let i = 0; i < list.length; i++) {
            let w = list[i];
            if (w.focused && (w.workspaceId <= 0 || w.workspaceId === activeWorkspaceId)) {
                return w;
            }
        }
        return null;
    }

    readonly property var workspaces: Util.collectWorkspaces(windows, activeWorkspaceId)

    readonly property int totalRssKiB: {
        let seen = {};
        let sum = 0;
        let list = windows;
        for (let i = 0; i < list.length; i++) {
            let w = list[i];
            if (w.pid > 0 && w.rssKiB > 0 && !seen[w.pid]) {
                seen[w.pid] = true;
                sum += w.rssKiB;
            }
        }
        return sum;
    }

    readonly property int floatingCount: {
        let n = 0;
        let list = windows;
        for (let i = 0; i < list.length; i++) if (list[i].floating) n++;
        return n;
    }

    readonly property int xwaylandCount: {
        let n = 0;
        let list = windows;
        for (let i = 0; i < list.length; i++) if (list[i].xwayland) n++;
        return n;
    }

    function subscribe() {
        subscribers++;
        if (subscribers === 1 && hasCompositorPerm && hasExecPerm) {
            refresh();
        }
    }

    function unsubscribe() {
        subscribers = Math.max(0, subscribers - 1);
        if (subscribers === 0) {
            pollTimer.stop();
            debounceTimer.stop();
            postActionTimer.stop();
            _hasRichData = false;
            _rawRichWindows = [];
        }
    }

    onHasExecPermChanged: {
        if (!hasExecPerm) {
            _hasRichData = false;
            _rawRichWindows = [];
            _psMap = ({});
            _monitors = [];
            _monitorsLoaded = false;
            _backendBusy = false;
            _psBusy = false;
            busy = false;
        } else if (subscribers > 0 && hasCompositorPerm) {
            refresh();
        }
    }

    onHasCompositorPermChanged: {
        if (!hasCompositorPerm) {
            _hasRichData = false;
            _rawRichWindows = [];
            _psMap = ({});
            pollTimer.stop();
            debounceTimer.stop();
        } else if (subscribers > 0 && hasExecPerm) {
            refresh();
        }
    }

    onShowMetricsChanged: {
        if (!showMetrics) {
            _psMap = ({});
        } else if (subscribers > 0 && hasExecPerm && _hasRichData) {
            _refreshPsMetrics();
        }
    }

    onBaseWindowsChanged: {
        if (subscribers > 0 && richControlsAvailable) {
            debounceTimer.restart();
        }
    }

    onActiveWorkspaceIndexChanged: {
        if (subscribers > 0 && richControlsAvailable) {
            debounceTimer.restart();
        }
    }

    Timer {
        id: pollTimer
        interval: root.refreshMs
        repeat: true
        running: root.subscribers > 0 && root.richControlsAvailable
        onTriggered: root.refresh()
    }

    Timer {
        id: debounceTimer
        interval: 120
        repeat: false
        onTriggered: root.refresh()
    }

    Timer {
        id: postActionTimer
        interval: 160
        repeat: false
        onTriggered: root.refresh()
    }

    function _schedulePostActionRefresh() {
        if (subscribers > 0 && richControlsAvailable) {
            postActionTimer.restart();
        }
    }

    function refresh() {
        if (!plugin || !hasCompositorPerm || !hasExecPerm) return;
        if (!richControlsAvailable) return;
        if (_backendBusy) return;

        if (backendKind === "hyprland") {
            _refreshHyprland();
        } else if (backendKind === "niri") {
            _refreshNiri();
        } else if (backendKind === "sway") {
            _refreshSway();
        }
    }

    function _refreshHyprland() {
        _backendBusy = true;
        busy = true;
        let fetchClients = function() {
            let started = plugin.exec(["hyprctl", "-j", "clients"], function(code, out) {
                _backendBusy = false;
                busy = _psBusy;
                if (code === 0 && out) {
                    try {
                        let parsed = JSON.parse(out);
                        if (Array.isArray(parsed)) {
                            _rawRichWindows = Util.normalizeHyprland(parsed, _monitors, baseWindows);
                            _hasRichData = true;
                            if (showMetrics && subscribers > 0) _refreshPsMetrics();
                        }
                    } catch (e) {}
                }
            }, { timeout: 3000 });
            if (!started) {
                _backendBusy = false;
                busy = false;
            }
        };

        if (!_monitorsLoaded) {
            let startedMon = plugin.exec(["hyprctl", "-j", "monitors"], function(code, out) {
                if (code === 0 && out) {
                    try {
                        let parsed = JSON.parse(out);
                        if (Array.isArray(parsed)) {
                            _monitors = parsed;
                            _monitorsLoaded = true;
                        }
                    } catch (e) {}
                }
                fetchClients();
            }, { timeout: 3000 });
            if (!startedMon) fetchClients();
        } else {
            fetchClients();
        }
    }

    function _refreshNiri() {
        _backendBusy = true;
        busy = true;
        let startedWs = plugin.exec(["niri", "msg", "-j", "workspaces"], function(wsCode, wsOut) {
            let wsList = [];
            if (wsCode === 0 && wsOut) {
                try {
                    let parsedWs = JSON.parse(wsOut);
                    if (Array.isArray(parsedWs)) wsList = parsedWs;
                } catch (e) {}
            }
            let startedWin = plugin.exec(["niri", "msg", "-j", "windows"], function(winCode, winOut) {
                _backendBusy = false;
                busy = _psBusy;
                if (winCode === 0 && winOut) {
                    try {
                        let parsedWin = JSON.parse(winOut);
                        if (Array.isArray(parsedWin)) {
                            _rawRichWindows = Util.normalizeNiri(parsedWin, wsList, baseWindows);
                            _hasRichData = true;
                            if (showMetrics && subscribers > 0) _refreshPsMetrics();
                        }
                    } catch (e) {}
                }
            }, { timeout: 3000 });
            if (!startedWin) {
                _backendBusy = false;
                busy = false;
            }
        }, { timeout: 3000 });
        if (!startedWs) {
            _backendBusy = false;
            busy = false;
        }
    }

    function _refreshSway() {
        _backendBusy = true;
        busy = true;
        let started = plugin.exec(["swaymsg", "-t", "get_tree"], function(code, out) {
            _backendBusy = false;
            busy = _psBusy;
            if (code === 0 && out) {
                try {
                    let tree = JSON.parse(out);
                    let list = [];
                    Util.extractSwayWindows(tree, { output: "", workspaceId: 1, workspaceLabel: "1", floating: false }, list);
                    _rawRichWindows = list;
                    _hasRichData = true;
                    if (showMetrics && subscribers > 0) _refreshPsMetrics();
                } catch (e) {}
            }
        }, { timeout: 3000 });
        if (!started) {
            _backendBusy = false;
            busy = false;
        }
    }

    function _refreshPsMetrics() {
        if (!plugin || !hasExecPerm || !showMetrics || _psBusy) return;
        let pids = [];
        let seen = {};
        for (let i = 0; i < _rawRichWindows.length && pids.length < 48; i++) {
            let pid = _rawRichWindows[i].pid;
            if (Util.isPositiveInt(pid) && !seen[pid]) {
                seen[pid] = true;
                pids.push(String(pid));
            }
        }
        if (pids.length === 0) {
            _psMap = ({});
            return;
        }
        _psBusy = true;
        busy = true;
        let started = plugin.exec(["ps", "-o", "pid=,rss=,pcpu=,etime=,nlwp=", "-p", pids.join(",")], function(code, out) {
            _psBusy = false;
            busy = _backendBusy;
            if (code === 0 && out) {
                _psMap = Util.parsePsOutput(out);
            }
        }, { timeout: 3000 });
        if (!started) {
            _psBusy = false;
            busy = _backendBusy;
        }
    }

    // --- Window & Workspace Controls ---

    function focusWorkspace(wsId) {
        if (!hasCompositorPerm) return;
        let id = Math.floor(Number(wsId));
        if (!isFinite(id) || id < 1 || id > 99) return;
        if (backendKind === "hyprland" && hasExecPerm && plugin) {
            _hyprDispatch("hl.dsp.focus({ workspace = " + id + " })", "workspace", String(id), function() {
                _schedulePostActionRefresh();
            });
            return;
        }
        if (comp && typeof comp.focusWorkspace === "function") {
            comp.focusWorkspace(id - 1);
            _schedulePostActionRefresh();
        }
    }

    function cycleWorkspace(delta) {
        if (!hasCompositorPerm) return;
        let list = workspaces;
        if (list.length <= 1) {
            let next = Math.max(1, activeWorkspaceId + (delta > 0 ? 1 : -1));
            focusWorkspace(next);
            return;
        }
        let idx = list.findIndex(w => w.id === activeWorkspaceId);
        if (idx < 0) idx = 0;
        let targetIdx = (idx + (delta > 0 ? 1 : -1) + list.length) % list.length;
        focusWorkspace(list[targetIdx].id);
    }

    function focusWindow(win) {
        if (!win || !hasCompositorPerm) return;
        if (hasExecPerm && plugin) {
            if (backendKind === "hyprland" && Util.isValidHexAddr(win.backendId)) {
                let target = "address:" + win.backendId;
                _hyprDispatch("hl.dsp.focus({ window = \"" + target + "\" })", "focuswindow", target, function() {
                    _schedulePostActionRefresh();
                });
                return;
            }
            if (backendKind === "niri" && Util.isPositiveInt(win.backendId)) {
                plugin.exec(["niri", "msg", "action", "focus-window", "--id", String(win.backendId)], function() {
                    _schedulePostActionRefresh();
                }, { timeout: 2500 });
                return;
            }
            if (backendKind === "sway" && Util.isPositiveInt(win.backendId)) {
                plugin.exec(["swaymsg", "[con_id=" + String(win.backendId) + "] focus"], function() {
                    _schedulePostActionRefresh();
                }, { timeout: 2500 });
                return;
            }
        }
        if (comp && typeof comp.focusWindow === "function") {
            let cid = (win.compositorId !== undefined && win.compositorId !== null) ? win.compositorId : win.id;
            comp.focusWindow(cid);
            _schedulePostActionRefresh();
        }
    }

    function toggleFloating(win) {
        if (!win || !richControlsAvailable || !plugin) return;
        if (backendKind === "hyprland" && Util.isValidHexAddr(win.backendId)) {
            let target = "address:" + win.backendId;
            _hyprDispatch("hl.dsp.window.float({ window = \"" + target + "\", action = \"toggle\" })", "togglefloating", target, function() {
                _schedulePostActionRefresh();
            });
        } else if (backendKind === "niri" && Util.isPositiveInt(win.backendId)) {
            plugin.exec(["niri", "msg", "action", "toggle-window-floating", "--id", String(win.backendId)], function() {
                _schedulePostActionRefresh();
            }, { timeout: 2500 });
        } else if (backendKind === "sway" && Util.isPositiveInt(win.backendId)) {
            plugin.exec(["swaymsg", "[con_id=" + String(win.backendId) + "] floating toggle"], function() {
                _schedulePostActionRefresh();
            }, { timeout: 2500 });
        }
    }

    function toggleFullscreen(win) {
        if (!win || !richControlsAvailable || !plugin) return;
        if (backendKind === "hyprland" && Util.isValidHexAddr(win.backendId)) {
            let target = "address:" + win.backendId;
            if (_hyprDispatchMode === "legacy") {
                _hyprDispatch("", "focuswindow", target, function() {
                    _hyprDispatch("", "fullscreen", "0", function() {
                        _schedulePostActionRefresh();
                    });
                });
            } else {
                _hyprDispatch("hl.dsp.window.fullscreen({ window = \"" + target + "\", mode = \"fullscreen\" })", "fullscreen", "0", function() {
                    _schedulePostActionRefresh();
                });
            }
        } else if (backendKind === "niri" && Util.isPositiveInt(win.backendId)) {
            plugin.exec(["niri", "msg", "action", "focus-window", "--id", String(win.backendId)], function() {
                plugin.exec(["niri", "msg", "action", "fullscreen-window"], function() {
                    _schedulePostActionRefresh();
                }, { timeout: 2500 });
            }, { timeout: 2500 });
        } else if (backendKind === "sway" && Util.isPositiveInt(win.backendId)) {
            plugin.exec(["swaymsg", "[con_id=" + String(win.backendId) + "] fullscreen toggle"], function() {
                _schedulePostActionRefresh();
            }, { timeout: 2500 });
        }
    }

    function togglePin(win) {
        if (!win || !supportsPin || !plugin) return;
        if (backendKind === "hyprland" && Util.isValidHexAddr(win.backendId)) {
            let target = "address:" + win.backendId;
            let doPin = function() {
                _hyprDispatch("hl.dsp.window.pin({ window = \"" + target + "\" })", "pin", target, function() {
                    _schedulePostActionRefresh();
                });
            };
            if (!win.floating && !win.pinned) {
                _hyprDispatch("hl.dsp.window.float({ window = \"" + target + "\", action = \"toggle\" })", "togglefloating", target, function() {
                    doPin();
                });
            } else {
                doPin();
            }
        } else if (backendKind === "sway" && Util.isPositiveInt(win.backendId)) {
            plugin.exec(["swaymsg", "[con_id=" + String(win.backendId) + "] sticky toggle"], function() {
                _schedulePostActionRefresh();
            }, { timeout: 2500 });
        }
    }

    function centerWindow(win) {
        if (!win || !supportsCenterAndResize || !plugin) return;
        if (backendKind === "hyprland" && Util.isValidHexAddr(win.backendId)) {
            let target = "address:" + win.backendId;
            let doCenter = function() {
                if (_hyprDispatchMode === "legacy") {
                    _hyprDispatch("", "focuswindow", target, function() {
                        _hyprDispatch("", "centerwindow", "", function() {
                            _schedulePostActionRefresh();
                        });
                    });
                } else {
                    _hyprDispatch("hl.dsp.window.center({ window = \"" + target + "\" })", "centerwindow", "", function() {
                        _schedulePostActionRefresh();
                    });
                }
            };
            if (!win.floating) {
                _hyprDispatch("hl.dsp.window.float({ window = \"" + target + "\", action = \"toggle\" })", "togglefloating", target, function() {
                    doCenter();
                });
            } else {
                doCenter();
            }
        } else if (backendKind === "sway" && Util.isPositiveInt(win.backendId)) {
            plugin.exec(["swaymsg", "[con_id=" + String(win.backendId) + "] floating enable, move position center"], function() {
                _schedulePostActionRefresh();
            }, { timeout: 2500 });
        }
    }

    function resizeFloatingPercent(win, pct) {
        if (!win || !supportsCenterAndResize || !plugin) return;
        let ratio = Math.max(25, Math.min(96, Number(pct) || 70)) / 100;
        let monW = Math.max(640, Number(win.monitorWidth) || 1920);
        let monH = Math.max(480, Number(win.monitorHeight) || 1080);
        let tw = Math.max(360, Math.round(monW * ratio));
        let th = Math.max(260, Math.round(monH * ratio));

        if (backendKind === "hyprland" && Util.isValidHexAddr(win.backendId)) {
            let target = "address:" + win.backendId;
            let doResize = function() {
                let luaResize = "hl.dsp.window.resize({ window = \"" + target + "\", x = " + tw + ", y = " + th + ", exact = true })";
                let legacyArg = "exact " + tw + " " + th + "," + target;
                _hyprDispatch(luaResize, "resizewindowpixel", legacyArg, function() {
                    if (_hyprDispatchMode === "legacy") {
                        _hyprDispatch("", "focuswindow", target, function() {
                            _hyprDispatch("", "centerwindow", "", function() {
                                _schedulePostActionRefresh();
                            });
                        });
                    } else {
                        _hyprDispatch("hl.dsp.window.center({ window = \"" + target + "\" })", "centerwindow", "", function() {
                            _schedulePostActionRefresh();
                        });
                    }
                });
            };
            if (!win.floating) {
                _hyprDispatch("hl.dsp.window.float({ window = \"" + target + "\", action = \"toggle\" })", "togglefloating", target, function() {
                    doResize();
                });
            } else {
                doResize();
            }
        } else if (backendKind === "sway" && Util.isPositiveInt(win.backendId)) {
            plugin.exec(["swaymsg", "[con_id=" + String(win.backendId) + "] floating enable, resize set " + tw + " px " + th + " px, move position center"], function() {
                _schedulePostActionRefresh();
            }, { timeout: 2500 });
        }
    }

    function moveToWorkspace(win, wsId, follow) {
        if (!win || !richControlsAvailable || !plugin) return;
        let id = Math.floor(Number(wsId));
        if (!isFinite(id) || id < 1 || id > 99) return;
        if (backendKind === "hyprland" && Util.isValidHexAddr(win.backendId)) {
            let target = "address:" + win.backendId;
            let luaMove = "hl.dsp.window.move({ window = \"" + target + "\", workspace = " + id + ", silent = " + (follow ? "false" : "true") + " })";
            let legacyCmd = follow ? "movetoworkspace" : "movetoworkspacesilent";
            _hyprDispatch(luaMove, legacyCmd, String(id) + "," + target, function() {
                _schedulePostActionRefresh();
            });
        } else if (backendKind === "niri" && Util.isPositiveInt(win.backendId)) {
            plugin.exec(["niri", "msg", "action", "focus-window", "--id", String(win.backendId)], function() {
                plugin.exec(["niri", "msg", "action", "move-window-to-workspace", String(id)], function() {
                    _schedulePostActionRefresh();
                }, { timeout: 2500 });
            }, { timeout: 2500 });
        } else if (backendKind === "sway" && Util.isPositiveInt(win.backendId)) {
            let action = "[con_id=" + String(win.backendId) + "] move container to workspace number " + String(id);
            if (follow) action += "; workspace number " + String(id);
            plugin.exec(["swaymsg", action], function() {
                _schedulePostActionRefresh();
            }, { timeout: 2500 });
        }
    }

    function closeWindow(win) {
        if (!win || !richControlsAvailable || !plugin) return;
        if (backendKind === "hyprland" && Util.isValidHexAddr(win.backendId)) {
            let target = "address:" + win.backendId;
            _hyprDispatch("hl.dsp.window.close({ window = \"" + target + "\" })", "closewindow", target, function() {
                _schedulePostActionRefresh();
            });
        } else if (backendKind === "niri" && Util.isPositiveInt(win.backendId)) {
            plugin.exec(["niri", "msg", "action", "close-window", "--id", String(win.backendId)], function() {
                _schedulePostActionRefresh();
            }, { timeout: 2500 });
        } else if (backendKind === "sway" && Util.isPositiveInt(win.backendId)) {
            plugin.exec(["swaymsg", "[con_id=" + String(win.backendId) + "] kill"], function() {
                _schedulePostActionRefresh();
            }, { timeout: 2500 });
        }
    }

    function forceKillWindow(win) {
        if (!win || !richControlsAvailable || !plugin) return;
        if (backendKind === "hyprland" && Util.isValidHexAddr(win.backendId)) {
            let target = "address:" + win.backendId;
            _hyprDispatch("hl.dsp.window.kill({ window = \"" + target + "\" })", "killwindow", target, function() {
                _schedulePostActionRefresh();
            });
        } else {
            closeWindow(win);
        }
    }
}
