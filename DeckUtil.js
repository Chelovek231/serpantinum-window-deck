.pragma library

// Pure JS helpers for Window Deck (kept Qt-free so Node can unit-test all logic).

function isValidHexAddr(value) {
    return typeof value === "string" && /^0x[0-9a-fA-F]{1,24}$/.test(value);
}

function isPositiveInt(value) {
    var n = Number(value);
    return isFinite(n) && Math.floor(n) === n && n > 0;
}

function appIcon(appId, title) {
    var raw = (String(appId || "") + " " + String(title || "")).toLowerCase();
    if (/firefox|librewolf|floorp|zen/.test(raw)) return "󰈹";
    if (/chrom|brave|vivaldi|edge|opera|thorium/.test(raw)) return "󰊯";
    if (/kitty|alacritty|foot|wezterm|ghostty|konsole|xterm|urxvt|st-256color|terminal/.test(raw)) return "󰆍";
    if (/code|vscodium|antigravity|cursor|zed|sublime|jetbrains|idea|pycharm|clion|kate/.test(raw)) return "󰨞";
    if (/nvim|neovim|vim|emacs|helix/.test(raw)) return "";
    if (/spotify|ncspot|rhythmbox|clementine|strawberry|mpv|vlc|celluloid|audacious/.test(raw)) return "󰓇";
    if (/telegram|ayugram|kotatogram/.test(raw)) return "";
    if (/discord|vesktop|webcord|armcord|element|slack|signal/.test(raw)) return "󰙯";
    if (/steam|lutris|heroic|bottles|minecraft|factorio|gamescope|prism/.test(raw)) return "󰓓";
    if (/obsidian|notion|logseq|joplin|libreoffice|soffice|onlyoffice/.test(raw)) return "󰠮";
    if (/dolphin|nautilus|thunar|nemo|pcmanfm|yazi|ranger|files/.test(raw)) return "󰉋";
    if (/gimp|krita|inkscape|blender|darktable|figma|aseprite/.test(raw)) return "󰏘";
    if (/obs|kdenlive|davinci|audacity|reaper|ardour/.test(raw)) return "󰕧";
    if (/thunderbird|geary|mailspring|evolution/.test(raw)) return "󰇮";
    if (/qbittorrent|transmission|deluge|aria/.test(raw)) return "󰇚";
    if (/pavucontrol|easyeffects|helvum|qpwgraph|wiremix/.test(raw)) return "󰕾";
    if (/btop|htop|missioncenter|systemmonitor|nvtop/.test(raw)) return "󰍛";
    if (/vpn|amnezia|wireguard|tailscale/.test(raw)) return "󰖂";
    if (/zathura|evince|okular|foliate|calibre|pdf/.test(raw)) return "󰈙";
    if (/imv|feh|loupe|swayimg|gwenview|eog/.test(raw)) return "󰋩";
    if (/settings|controlcenter|nwg-look|qt6ct|kvantum/.test(raw)) return "󰒓";
    return "󰖯";
}

function shortAppName(appId) {
    var s = String(appId || "").trim();
    if (!s) return "Unknown";
    if (s.indexOf(".") >= 0 && /^(org|com|net|io|dev|app|me|de|ru)\./i.test(s)) {
        var parts = s.split(".");
        s = parts[parts.length - 1] || s;
    }
    s = s.replace(/^steam_app_/, "Steam #");
    return s;
}

function formatMemory(rssKiB) {
    var kb = Number(rssKiB || 0);
    if (!isFinite(kb) || kb <= 0) return "—";
    var mb = kb / 1024;
    if (mb >= 1024) return (mb / 1024).toFixed(2) + " GB";
    if (mb >= 100) return Math.round(mb) + " MB";
    return mb.toFixed(1) + " MB";
}

function formatCpu(pct) {
    var n = Number(pct);
    if (!isFinite(n) || n < 0) return "—";
    if (n >= 10) return Math.round(n) + "%";
    return n.toFixed(1) + "%";
}

function formatElapsed(raw) {
    var s = String(raw || "").trim();
    if (!s) return "—";
    // ps etime formats: [[DD-]hh:]mm:ss
    var days = 0;
    var dash = s.indexOf("-");
    if (dash >= 0) {
        days = parseInt(s.slice(0, dash), 10) || 0;
        s = s.slice(dash + 1);
    }
    var parts = s.split(":").map(function(x) { return parseInt(x, 10) || 0; });
    var h = 0, m = 0, sec = 0;
    if (parts.length === 3) { h = parts[0]; m = parts[1]; sec = parts[2]; }
    else if (parts.length === 2) { m = parts[0]; sec = parts[1]; }
    else if (parts.length === 1) { sec = parts[0]; }
    if (days > 0) return days + "d " + h + "h";
    if (h > 0) return h + "h " + m + "m";
    if (m > 0) return m + "m " + sec + "s";
    return sec + "s";
}

function parsePsOutput(text) {
    var map = {};
    if (typeof text !== "string" || !text.trim()) return map;
    var lines = text.split(/\r?\n/);
    for (var i = 0; i < lines.length; i++) {
        var line = lines[i].trim();
        if (!line) continue;
        var cols = line.split(/\s+/);
        if (cols.length < 4) continue;
        var pid = parseInt(cols[0], 10);
        if (!isFinite(pid) || pid <= 0) continue;
        map[pid] = {
            pid: pid,
            rssKiB: parseInt(cols[1], 10) || 0,
            cpuPct: parseFloat(cols[2]) || 0,
            etime: cols[3] || "",
            threads: cols.length >= 5 ? (parseInt(cols[4], 10) || 1) : 1
        };
    }
    return map;
}

function extractSwayWindows(node, ctx, out) {
    if (!node || typeof node !== "object") return;
    var nextCtx = {
        output: ctx.output,
        workspaceId: ctx.workspaceId,
        workspaceLabel: ctx.workspaceLabel,
        floating: ctx.floating
    };
    if (node.type === "output" && node.name && node.name !== "__i3") {
        nextCtx.output = String(node.name);
    } else if (node.type === "workspace" && node.name && node.name !== "__i3_scratch") {
        nextCtx.workspaceLabel = String(node.name);
        var num = Number(node.num);
        nextCtx.workspaceId = isFinite(num) && num > 0 ? num : (parseInt(node.name, 10) || 1);
    }
    var isWin = (node.type === "con" || node.type === "floating_con") &&
                (node.pid > 0 || node.app_id || (node.window_properties && node.window_properties.class));
    if (isWin && node.name !== null) {
        var rect = node.rect || {};
        var cls = node.app_id || (node.window_properties && node.window_properties.class) || "";
        out.push({
            id: String(node.id),
            backendId: String(node.id),
            backend: "sway",
            appId: String(cls),
            initialClass: String(cls),
            title: String(node.name || cls || "Untitled"),
            workspaceId: nextCtx.workspaceId,
            workspaceLabel: nextCtx.workspaceLabel || String(nextCtx.workspaceId),
            output: nextCtx.output || "",
            focused: node.focused === true,
            floating: node.type === "floating_con" || nextCtx.floating === true,
            fullscreen: Number(node.fullscreen_mode || 0) > 0,
            pinned: node.sticky === true,
            xwayland: !!node.window && !node.app_id,
            inhibitingIdle: node.inhibit_idle === true,
            pid: Number(node.pid || 0),
            x: Number(rect.x || 0),
            y: Number(rect.y || 0),
            w: Number(rect.width || 0),
            h: Number(rect.height || 0),
            focusHistory: node.focused ? 0 : 10
        });
    }
    var kids = Array.isArray(node.nodes) ? node.nodes : [];
    for (var i = 0; i < kids.length; i++) {
        extractSwayWindows(kids[i], nextCtx, out);
    }
    var floats = Array.isArray(node.floating_nodes) ? node.floating_nodes : [];
    var floatCtx = {
        output: nextCtx.output,
        workspaceId: nextCtx.workspaceId,
        workspaceLabel: nextCtx.workspaceLabel,
        floating: true
    };
    for (var j = 0; j < floats.length; j++) {
        extractSwayWindows(floats[j], floatCtx, out);
    }
}

function normalizeHyprland(clients, monitors, baseWindows) {
    var monById = {};
    var monList = Array.isArray(monitors) ? monitors : [];
    for (var m = 0; m < monList.length; m++) {
        var mon = monList[m];
        if (!mon) continue;
        monById[mon.id] = {
            id: mon.id,
            name: String(mon.name || ""),
            x: Number(mon.x || 0),
            y: Number(mon.y || 0),
            w: Number(mon.width || 1920),
            h: Number(mon.height || 1080),
            scale: Number(mon.scale || 1)
        };
    }

    var focusedBaseId = "";
    var baseByKey = {};
    var baseByAddr = {};
    var bases = Array.isArray(baseWindows) ? baseWindows : [];
    for (var b = 0; b < bases.length; b++) {
        var bw = bases[b];
        if (!bw) continue;
        if (bw.focused) focusedBaseId = String(bw.id || "");
        var bAddr = _extractBackendId(bw.id, "hyprland");
        if (bAddr && !baseByAddr[bAddr]) baseByAddr[bAddr] = bw;
        var k = String(bw.appId || "").toLowerCase() + "\u0000" + String(bw.title || "");
        if (!baseByKey[k]) baseByKey[k] = bw;
    }

    var out = [];
    var list = Array.isArray(clients) ? clients : [];
    for (var i = 0; i < list.length; i++) {
        var c = list[i];
        if (!c || c.mapped === false) continue;
        var wsObj = c.workspace || {};
        var wsId = Number(wsObj.id);
        if (!isFinite(wsId)) wsId = 1;
        var wsLabel = String(wsObj.name || wsId);
        var monInfo = monById[c.monitor] || null;
        var at = Array.isArray(c.at) ? c.at : [0, 0];
        var sz = Array.isArray(c.size) ? c.size : [0, 0];
        var cls = String(c["class"] || c.initialClass || "");
        var title = String(c.title || c.initialTitle || cls || "Untitled");
        var key = cls.toLowerCase() + "\u0000" + title;
        var addr = String(c.address || "").toLowerCase();
        var matched = (addr && baseByAddr[addr]) ? baseByAddr[addr] : (baseByKey[key] || null);
        out.push({
            id: addr || (matched ? String(matched.id) : ("hypr-" + i)),
            compositorId: matched ? matched.id : null,
            backendId: addr,
            backend: "hyprland",
            appId: cls,
            initialClass: String(c.initialClass || cls),
            title: title,
            workspaceId: wsId,
            workspaceIndex: wsId > 0 ? wsId - 1 : wsId,
            workspaceLabel: wsLabel,
            output: monInfo ? monInfo.name : ("mon-" + c.monitor),
            monitorWidth: monInfo ? Math.round(monInfo.w / Math.max(0.25, monInfo.scale)) : 1920,
            monitorHeight: monInfo ? Math.round(monInfo.h / Math.max(0.25, monInfo.scale)) : 1080,
            monitorX: monInfo ? monInfo.x : 0,
            monitorY: monInfo ? monInfo.y : 0,
            focused: Number(c.focusHistoryID) === 0 || (matched && String(matched.id) === focusedBaseId),
            floating: c.floating === true,
            fullscreen: Number(c.fullscreen || 0) > 0 || Number(c.fullscreenClient || 0) > 0,
            pinned: c.pinned === true,
            xwayland: c.xwayland === true,
            inhibitingIdle: c.inhibitingIdle === true,
            pid: Number(c.pid || 0),
            x: Number(at[0] || 0),
            y: Number(at[1] || 0),
            w: Number(sz[0] || 0),
            h: Number(sz[1] || 0),
            focusHistory: Number(c.focusHistoryID !== undefined ? c.focusHistoryID : 99)
        });
    }
    return out;
}

function normalizeNiri(niriWindows, niriWorkspaces, baseWindows) {
    var wsById = {};
    var wsList = Array.isArray(niriWorkspaces) ? niriWorkspaces : [];
    for (var w = 0; w < wsList.length; w++) {
        var ws = wsList[w];
        if (!ws) continue;
        wsById[ws.id] = {
            idx: Number(ws.idx || (w + 1)),
            name: ws.name ? String(ws.name) : String(ws.idx || (w + 1)),
            output: String(ws.output || "")
        };
    }

    var out = [];
    var list = Array.isArray(niriWindows) ? niriWindows : [];
    for (var i = 0; i < list.length; i++) {
        var nw = list[i];
        if (!nw) continue;
        var wsInfo = wsById[nw.workspace_id] || { idx: 1, name: "1", output: "" };
        var layout = nw.layout || {};
        var sz = Array.isArray(layout.window_size) ? layout.window_size : [0, 0];
        var pos = Array.isArray(layout.tile_pos_in_workspace_view) ? layout.tile_pos_in_workspace_view : [0, 0];
        out.push({
            id: String(nw.id),
            compositorId: nw.id,
            backendId: String(nw.id),
            backend: "niri",
            appId: String(nw.app_id || ""),
            initialClass: String(nw.app_id || ""),
            title: String(nw.title || nw.app_id || "Untitled"),
            workspaceId: wsInfo.idx,
            workspaceIndex: wsInfo.idx - 1,
            workspaceLabel: wsInfo.name,
            output: wsInfo.output,
            monitorWidth: 1920,
            monitorHeight: 1080,
            monitorX: 0,
            monitorY: 0,
            focused: nw.is_focused === true,
            floating: nw.is_floating === true,
            fullscreen: false,
            pinned: false,
            xwayland: false,
            inhibitingIdle: false,
            pid: Number(nw.pid || 0),
            x: Number(pos[0] || 0),
            y: Number(pos[1] || 0),
            w: Number(sz[0] || 0),
            h: Number(sz[1] || 0),
            focusHistory: nw.is_focused ? 0 : 10
        });
    }
    return out;
}

function _extractBackendId(rawId, compName) {
    if (rawId === undefined || rawId === null) return "";
    var s = String(rawId).trim();
    if (!s) return "";
    if (s.indexOf("hypr:") === 0) {
        var addr = s.slice(5);
        if (/^[0-9a-fA-F]+$/.test(addr)) addr = "0x" + addr;
        return isValidHexAddr(addr) ? addr.toLowerCase() : "";
    }
    if (isValidHexAddr(s)) return s.toLowerCase();
    if (isPositiveInt(s)) return s;
    return "";
}

function normalizeGeneric(baseWindows, compName) {
    var out = [];
    var list = Array.isArray(baseWindows) ? baseWindows : [];
    for (var i = 0; i < list.length; i++) {
        var bw = list[i];
        if (!bw) continue;
        var wsIdx = Number(bw.workspace);
        var wsId = isFinite(wsIdx) && wsIdx >= 0 ? wsIdx + 1 : 0;
        var backendId = _extractBackendId(bw.id, compName);
        out.push({
            id: backendId || String(bw.id !== undefined ? bw.id : ("win-" + i)),
            compositorId: bw.id,
            backendId: backendId,
            backend: String(compName || "generic").toLowerCase(),
            appId: String(bw.appId || ""),
            initialClass: String(bw.appId || ""),
            title: String(bw.title || bw.appId || "Untitled"),
            workspaceId: wsId,
            workspaceIndex: isFinite(wsIdx) ? wsIdx : -1,
            workspaceLabel: String(bw.workspaceLabel || (wsId > 0 ? wsId : "—")),
            output: String(bw.output || ""),
            monitorWidth: 1920,
            monitorHeight: 1080,
            monitorX: 0,
            monitorY: 0,
            focused: bw.focused === true,
            floating: false,
            fullscreen: false,
            pinned: false,
            xwayland: false,
            inhibitingIdle: false,
            pid: 0,
            x: 0,
            y: 0,
            w: 0,
            h: 0,
            focusHistory: bw.focused ? 0 : (i + 1)
        });
    }
    return out;
}

function attachMetrics(windows, psMap) {
    var map = psMap || {};
    var out = [];
    for (var i = 0; i < windows.length; i++) {
        var w = windows[i];
        var m = (w.pid > 0 && map[w.pid]) ? map[w.pid] : null;
        out.push(Object.assign({}, w, {
            icon: appIcon(w.appId, w.title),
            shortApp: shortAppName(w.appId),
            rssKiB: m ? m.rssKiB : 0,
            cpuPct: m ? m.cpuPct : -1,
            etime: m ? m.etime : "",
            threads: m ? m.threads : 0
        }));
    }
    return out;
}

function collectWorkspaces(windows, activeWorkspaceId) {
    var byId = {};
    for (var i = 0; i < windows.length; i++) {
        var w = windows[i];
        if (!isFinite(w.workspaceId) || w.workspaceId <= 0) continue;
        if (!byId[w.workspaceId]) {
            byId[w.workspaceId] = {
                id: w.workspaceId,
                index: w.workspaceIndex !== undefined ? w.workspaceIndex : (w.workspaceId - 1),
                label: w.workspaceLabel || String(w.workspaceId),
                count: 0,
                hasFocused: false
            };
        }
        byId[w.workspaceId].count++;
        if (w.focused) byId[w.workspaceId].hasFocused = true;
    }
    if (isFinite(activeWorkspaceId) && activeWorkspaceId > 0 && !byId[activeWorkspaceId]) {
        byId[activeWorkspaceId] = {
            id: activeWorkspaceId,
            index: activeWorkspaceId - 1,
            label: String(activeWorkspaceId),
            count: 0,
            hasFocused: false
        };
    }
    return Object.keys(byId).map(function(k) { return byId[k]; }).sort(function(a, b) {
        return a.id - b.id;
    });
}

function filterAndSortWindows(windows, query, workspaceFilter, sortBy) {
    var q = String(query || "").trim().toLowerCase();
    var wsF = Number(workspaceFilter || 0);
    var filtered = [];
    for (var i = 0; i < windows.length; i++) {
        var w = windows[i];
        if (wsF > 0 && w.workspaceId !== wsF) continue;
        if (wsF === -2 && !w.floating) continue;
        if (q) {
            var hay = (w.title + " " + w.appId + " " + w.initialClass + " " + w.workspaceLabel + " " + w.pid + " " + w.output).toLowerCase();
            if (hay.indexOf(q) < 0) continue;
        }
        filtered.push(w);
    }
    filtered.sort(function(a, b) {
        if (sortBy === "memory") {
            if (b.rssKiB !== a.rssKiB) return b.rssKiB - a.rssKiB;
        } else if (sortBy === "cpu") {
            if (b.cpuPct !== a.cpuPct) return b.cpuPct - a.cpuPct;
        } else if (sortBy === "name") {
            var cmp = String(a.shortApp).localeCompare(String(b.shortApp));
            if (cmp !== 0) return cmp;
            return String(a.title).localeCompare(String(b.title));
        }
        if (a.workspaceId !== b.workspaceId) return a.workspaceId - b.workspaceId;
        if (a.focused !== b.focused) return a.focused ? -1 : 1;
        return a.focusHistory - b.focusHistory;
    });
    return filtered;
}

function computeMiniMapRects(windows, workspaceId, canvasW, canvasH) {
    var list = [];
    for (var i = 0; i < windows.length; i++) {
        var w = windows[i];
        if (workspaceId > 0 && w.workspaceId !== workspaceId) continue;
        list.push(w);
    }
    if (!list.length || canvasW <= 0 || canvasH <= 0) return [];

    var monX = list[0].monitorX || 0;
    var monY = list[0].monitorY || 0;
    var monW = Math.max(320, list[0].monitorWidth || 1920);
    var monH = Math.max(200, list[0].monitorHeight || 1080);

    var hasGeom = list.some(function(item) { return item.w > 0 && item.h > 0; });
    var rects = [];
    if (hasGeom) {
        // Expand bounds if windows span beyond nominal monitor box
        var minX = monX, minY = monY, maxX = monX + monW, maxY = monY + monH;
        for (var j = 0; j < list.length; j++) {
            var lw = list[j];
            if (lw.w <= 0 || lw.h <= 0) continue;
            if (lw.x < minX) minX = lw.x;
            if (lw.y < minY) minY = lw.y;
            if (lw.x + lw.w > maxX) maxX = lw.x + lw.w;
            if (lw.y + lw.h > maxY) maxY = lw.y + lw.h;
        }
        var spanW = Math.max(1, maxX - minX);
        var spanH = Math.max(1, maxY - minY);
        var scale = Math.min(canvasW / spanW, canvasH / spanH);
        var offX = (canvasW - spanW * scale) / 2;
        var offY = (canvasH - spanH * scale) / 2;

        for (var k = 0; k < list.length; k++) {
            var item = list[k];
            var rx = offX + (item.x - minX) * scale;
            var ry = offY + (item.y - minY) * scale;
            var rw = Math.max(14, item.w * scale);
            var rh = Math.max(10, item.h * scale);
            rects.push({
                id: item.id,
                x: Math.max(0, Math.min(canvasW - 14, rx)),
                y: Math.max(0, Math.min(canvasH - 10, ry)),
                w: Math.min(canvasW, rw),
                h: Math.min(canvasH, rh),
                icon: item.icon,
                shortApp: item.shortApp,
                focused: item.focused,
                floating: item.floating,
                fullscreen: item.fullscreen,
                zOrder: (item.floating ? 20 : 0) + (item.focused ? 10 : 0) + k
            });
        }
    } else {
        // Clean auto-tiling preview when compositor doesn't expose geometry
        var cols = list.length <= 1 ? 1 : (list.length <= 4 ? 2 : 3);
        var rows = Math.ceil(list.length / cols);
        var gap = 4;
        var cellW = Math.max(16, (canvasW - gap * (cols + 1)) / cols);
        var cellH = Math.max(12, (canvasH - gap * (rows + 1)) / rows);
        for (var t = 0; t < list.length; t++) {
            var col = t % cols;
            var row = Math.floor(t / cols);
            rects.push({
                id: list[t].id,
                x: gap + col * (cellW + gap),
                y: gap + row * (cellH + gap),
                w: cellW,
                h: cellH,
                icon: list[t].icon,
                shortApp: list[t].shortApp,
                focused: list[t].focused,
                floating: list[t].floating,
                fullscreen: list[t].fullscreen,
                zOrder: (list[t].focused ? 10 : 0) + t
            });
        }
    }
    return rects;
}

function previewSampleWindows() {
    return attachMetrics([
        {
            id: "0x1001", backendId: "0x1001", backend: "hyprland",
            appId: "firefox", initialClass: "firefox",
            title: "Serpantinum Documentation — Mozilla Firefox",
            workspaceId: 1, workspaceIndex: 0, workspaceLabel: "1", output: "DP-1",
            monitorWidth: 1920, monitorHeight: 1080, monitorX: 0, monitorY: 0,
            focused: true, floating: false, fullscreen: false, pinned: false,
            xwayland: false, inhibitingIdle: false, pid: 4120,
            x: 12, y: 48, w: 1120, h: 1018, focusHistory: 0
        },
        {
            id: "0x1002", backendId: "0x1002", backend: "hyprland",
            appId: "kitty", initialClass: "kitty",
            title: "nvim DeckPopup.qml — ~/window-deck",
            workspaceId: 1, workspaceIndex: 0, workspaceLabel: "1", output: "DP-1",
            monitorWidth: 1920, monitorHeight: 1080, monitorX: 0, monitorY: 0,
            focused: false, floating: false, fullscreen: false, pinned: false,
            xwayland: false, inhibitingIdle: false, pid: 4815,
            x: 1144, y: 48, w: 764, h: 610, focusHistory: 1
        },
        {
            id: "0x1003", backendId: "0x1003", backend: "hyprland",
            appId: "spotify", initialClass: "spotify",
            title: "Childish Gambino — Heartbeat",
            workspaceId: 1, workspaceIndex: 0, workspaceLabel: "1", output: "DP-1",
            monitorWidth: 1920, monitorHeight: 1080, monitorX: 0, monitorY: 0,
            focused: false, floating: true, fullscreen: false, pinned: true,
            xwayland: false, inhibitingIdle: false, pid: 5032,
            x: 1220, y: 676, w: 660, h: 380, focusHistory: 2
        },
        {
            id: "0x1004", backendId: "0x1004", backend: "hyprland",
            appId: "obsidian", initialClass: "obsidian",
            title: "Architecture Notes — Vault",
            workspaceId: 2, workspaceIndex: 1, workspaceLabel: "2", output: "DP-1",
            monitorWidth: 1920, monitorHeight: 1080, monitorX: 0, monitorY: 0,
            focused: false, floating: false, fullscreen: false, pinned: false,
            xwayland: false, inhibitingIdle: false, pid: 6210,
            x: 12, y: 48, w: 1896, h: 1018, focusHistory: 3
        }
    ], {
        4120: { pid: 4120, rssKiB: 548864, cpuPct: 4.2, etime: "02:14:08", threads: 46 },
        4815: { pid: 4815, rssKiB: 138240, cpuPct: 0.6, etime: "01:05:31", threads: 12 },
        5032: { pid: 5032, rssKiB: 312320, cpuPct: 1.8, etime: "00:42:19", threads: 28 },
        6210: { pid: 6210, rssKiB: 215040, cpuPct: 0.3, etime: "03:11:02", threads: 19 }
    });
}
