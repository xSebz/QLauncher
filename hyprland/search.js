.pragma library

// Busqueda de apps. rank(apps, query, counts) -> apps filtradas y ordenadas;
// parseWofiCache(text) -> {id: usos}.

// Clases de coincidencia (menor = mejor).
// Nombre: 0 exacto, 1 prefijo, 2 inicio de palabra, 3 subcadena.
// genericName/keywords/id: las mismas + 4. Luego subsecuencia (solo nombre) y comment.
var SUBSEQ = 8, COMMENT = 9, NONE = 10;

function norm(s) {
    return String(s || "").normalize("NFD").replace(/[̀-ͯ]/g, "")
        .toLowerCase().replace(/\s+/g, " ").trim();
}

function wordStart(t, i) {
    return i === 0 || !/[a-z0-9]/.test(t.charAt(i - 1));
}

function matchClass(t, q) {
    var i = t.indexOf(q);
    if (i < 0) return NONE;
    if (i === 0) return t.length === q.length ? 0 : 1;
    for (; i >= 0; i = t.indexOf(q, i + 1))
        if (wordStart(t, i)) return 2;
    return 3;
}

function nextWordStart(t, c, from) {
    for (var i = t.indexOf(c, from); i >= 0; i = t.indexOf(c, i + 1))
        if (wordStart(t, i)) return i;
    return -1;
}

// Subsecuencia acotada: empieza en inicio de palabra; saltar a otra palabra es
// gratis, pero dentro de una palabra solo se pueden omitir unas pocas letras.
function subsequence(t, q) {
    q = q.replace(/ /g, "");
    if (q.length < 2) return false;
    for (var start = nextWordStart(t, q[0], 0); start >= 0; start = nextWordStart(t, q[0], start + 1)) {
        var pos = start, budget = Math.min(q.length - 1, 3), k = 1;
        for (; k < q.length; k++) {
            var next = t.charAt(pos + 1) === q[k] ? pos + 1 : nextWordStart(t, q[k], pos + 1);
            if (next < 0) {
                next = t.indexOf(q[k], pos + 1);
                if (next < 0) break;
                budget -= next - pos - 1;
                if (budget < 0) break;
            }
            pos = next;
        }
        if (k === q.length) return true;
    }
    return false;
}

function classify(app, name, q) {
    var best = matchClass(name, q);
    if (best !== NONE) return best;
    // sin el prefijo DNS inverso, para que "org" o "com" no listen medio sistema
    var other = [app.genericName, String(app.id || "").replace(/^(org|com|io|net)\./, "")];
    var kw = app.keywords; // puede ser una lista QML, no un Array
    for (var i = 0; kw && i < kw.length; i++) other.push(kw[i]);
    for (var j = 0; j < other.length; j++)
        best = Math.min(best, matchClass(norm(other[j]), q) + 4);
    if (best < SUBSEQ) return best;
    if (subsequence(name, q)) return SUBSEQ;
    return norm(app.comment).indexOf(q) >= 0 ? COMMENT : NONE;
}

function cmp(a, b) {
    return a < b ? -1 : a > b ? 1 : 0;
}

function rank(apps, query, counts) {
    var q = norm(query), found = [];
    for (var i = 0; apps && i < apps.length; i++) {
        var app = apps[i];
        var name = norm(app.name);
        var cls = q ? classify(app, name, q) : 0;
        if (cls < NONE)
            found.push({ app: app, cls: cls, uses: Number(counts && counts[app.id]) || 0, name: name });
    }
    found.sort(function (a, b) {
        return a.cls - b.cls || b.uses - a.uses || cmp(a.name, b.name) || cmp(String(a.app.id), String(b.app.id));
    });
    return found.map(function (e) { return e.app; });
}

function parseWofiCache(text) {
    var counts = {};
    var rows = String(text || "").split("\n");
    for (var i = 0; i < rows.length; i++) {
        var m = /^\s*(\d+)\s+(?:.*\/)?([^\/]+)\.desktop\s*$/.exec(rows[i]);
        if (m) counts[m[2]] = (counts[m[2]] || 0) + Number(m[1]);
    }
    return counts;
}

// Nombre como StyledText con las letras que coinciden en color: primero tramo
// contiguo; si no, subsecuencia; si no hay (coincidio por keywords), sin color.
function highlight(name, query, color) {
    var chars = String(name || "").split("");
    var folded = chars.map(function (c) {
        return (c.normalize("NFD").replace(/[\u0300-\u036f]/g, "").toLowerCase() || " ").charAt(0);
    }).join("");
    var q = String(query || "").normalize("NFD").replace(/[\u0300-\u036f]/g, "").toLowerCase().trim();
    var on = {}, i, k, at = q ? folded.indexOf(q) : -1;
    if (at >= 0) {
        for (i = 0; i < q.length; i++) on[at + i] = true;
    } else if (q) {
        for (i = 0, k = 0; i < folded.length && k < q.length; i++)
            if (folded[i] === q[k]) { on[i] = true; k++; }
        if (k < q.length) on = {};
    }
    var out = "", open = false;
    for (i = 0; i < chars.length; i++) {
        if (!!on[i] !== open) { out += open ? "</font>" : '<font color="' + color + '">'; open = !open; }
        out += chars[i] === "&" ? "&amp;" : chars[i] === "<" ? "&lt;" : chars[i] === ">" ? "&gt;" : chars[i];
    }
    return open ? out + "</font>" : out;
}

if (typeof module !== "undefined") module.exports = { highlight: highlight, rank: rank, parseWofiCache: parseWofiCache };
