.pragma library
// Predice donde pondra dwindle la proxima ventana (coordenadas globales).
// d = {m: monitors, c: clients, p: cursorpos, r: workspacerules} de `hyprctl -j`.
// Es una estimacion: shell.qml la corrige con la ventana real cuando aparece.
function predict(d, name) {
    var m = (d.m || []).filter(function (x) { return x.name === name; })[0];
    if (!m) return null;
    var turned = m.transform % 2 === 1;
    var W = (turned ? m.height : m.width) / m.scale, H = (turned ? m.width : m.height) / m.scale;
    var rule = (d.r || []).filter(function (r) { return r.workspaceString === "m[" + name + "]" && r.gapsOut; })[0];
    var g = rule ? rule.gapsOut : [7, 7, 7, 7];          // arriba, derecha, abajo, izquierda
    var res = m.reserved || [0, 0, 0, 0];                // izquierda, arriba, derecha, abajo
    var area = { x: m.x + res[0] + g[3], y: m.y + res[1] + g[0],
                 w: W - res[0] - res[2] - g[1] - g[3], h: H - res[1] - res[3] - g[0] - g[2] };
    var tiled = (d.c || []).filter(function (c) {
        return c.workspace && c.workspace.id === m.activeWorkspace.id && !c.floating && !c.hidden && c.mapped !== false;
    }).sort(function (a, b) { return a.focusHistoryID - b.focusHistoryID; });
    if (!tiled.length) return area;
    var t = tiled[0], x = t.at[0], y = t.at[1], w = t.size[0], h = t.size[1];
    var cur = d.p || { x: x + w, y: y + h };
    if (w > h) {
        var hw = Math.round((w - 14) / 2);
        return { x: cur.x >= x + w / 2 ? x + w - hw : x, y: y, w: hw, h: h };
    }
    var hh = Math.round((h - 14) / 2);
    return { x: x, y: cur.y >= y + h / 2 ? y + h - hh : y, w: w, h: hh };
}

if (typeof module !== "undefined") module.exports = { predict: predict };
