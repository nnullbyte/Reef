.pragma library

// Notes' Markdown styling (SURFACES.md → Notes → Editor): the text as typed, styled. Every
// character of the note appears exactly once, in order, one paragraph per line, so a
// position in the editor is a position in the file: the markers (#, **, `, [ ]) stay,
// dimmed, and nothing is added or hidden. NoteEditor turns the editor's text back into the
// file's with getText().
//
//   render(text, look) → HTML for a RichText TextEdit
//   look: { text, dim, accent, error, code, codeBack, mono, sizes: { h1, h2, h3, body }, strong }
//
// Preview (look.preview true): the same styling with the markers hidden, for reading. Links
// are <a> links: a task's box is "task:<line>", a wikilink "note:<name>", else its URL.
// Positions then don't match the file; the preview is read-only.
//
// Also: lineAt(text, pos), taskAt(text, pos), linkAt(text, pos), for clicks.

function esc(s) {
    return s.replace(/&/g, "&amp;").replace(/</g, "&lt;").replace(/>/g, "&gt;");
}
function span(style, s) {
    return s === "" ? "" : `<span style="${style}">${esc(s)}</span>`;
}

// Inline styling of one stretch of text: code, links, wikilinks, bold, italic, strike.
function inline(s, k, base) {
    const dim = `color:${k.dim};`;
    const acc = `color:${k.accent};`;
    // A marker: dimmed while editing, gone in the preview.
    const mk = (s) => k.preview ? "" : span(dim, s);
    const a = (href, style, s) => `<a href="${esc(href)}" style="${style}">${esc(s)}</a>`;
    let out = "", i = 0;
    const rules = [
        // `code`
        { re: /`([^`]+)`/y, f: m => mk("`") + span(`font-family:'${k.mono}';background-color:${k.codeBack};` + base, m[1]) + mk("`") },
        // [[wikilink]]
        { re: /\[\[([^\]\n]+)\]\]/y, f: m => k.preview ? a("note:" + m[1].split(/[#|]/)[0].trim(), acc + "text-decoration:none;", m[1].includes("|") ? m[1].split("|")[1] : m[1]) : span(acc, m[0]) },
        // [text](url)
        { re: /\[([^\]\n]+)\]\(([^)\s]+)\)/y, f: m => k.preview ? a(m[2], acc + "text-decoration:underline;", m[1]) : span(dim, "[") + span(acc + "text-decoration:underline;", m[1]) + span(dim, "](" + m[2] + ")") },
        // bare URLs
        { re: /https?:\/\/[^\s<>()]+/y, f: m => k.preview ? a(m[0], acc + "text-decoration:underline;", m[0]) : span(acc + "text-decoration:underline;", m[0]) },
        // **bold** or __bold__
        { re: /(\*\*|__)(?=\S)([^\n]*?\S)\1/y, f: m => mk(m[1]) + `<span style="font-weight:${k.strong};${base}">${inline(m[2], k, base)}</span>` + mk(m[1]) },
        // ~~strike~~
        { re: /~~(?=\S)([^\n]*?\S)~~/y, f: m => mk("~~") + `<span style="text-decoration:line-through;${base}">${inline(m[1], k, base)}</span>` + mk("~~") },
        // *italic* or _italic_
        { re: /(\*|_)(?=\S)([^\n*_]*?\S)\1/y, f: m => mk(m[1]) + `<span style="font-style:italic;${base}">${inline(m[2], k, base)}</span>` + mk(m[1]) }
    ];
    let plain = "";
    while (i < s.length) {
        let hit = null;
        for (const r of rules) {
            r.re.lastIndex = i;
            const m = r.re.exec(s);
            if (m && m[0].length > 0) {
                hit = { html: r.f(m), len: m[0].length };
                break;
            }
        }
        if (hit) {
            out += span(base, plain) + hit.html;
            plain = "";
            i += hit.len;
        } else {
            plain += s[i];
            i++;
        }
    }
    return out + span(base, plain);
}

function render(text, k) {
    const lines = text.split("\n");
    let html = "";
    let fence = false;
    // YAML front matter (Obsidian's properties): dimmed, as written.
    let front = lines.length > 1 && lines[0] === "---" ? lines.indexOf("---", 1) : -1;
    const color = `color:${k.text};`;
    const p = (style, body) => `<p style="margin-top:0;margin-bottom:0;white-space:pre-wrap;${style}">${body}</p>`;
    for (let n = 0; n < lines.length; n++) {
        const line = lines[n];
        if (n <= front && line !== "") {
            if (k.preview)
                continue;
            html += p("", span(`color:${k.dim};font-family:'${k.mono}';`, line));
            continue;
        }
        // An empty line: Qt keeps an empty paragraph only when it's marked as one (as its
        // own HTML export does); the <br /> in it adds no character.
        if (line === "") {
            html += `<p style="-qt-paragraph-type:empty;margin-top:0;margin-bottom:0;"><br /></p>`;
            continue;
        }
        // Code fences: the fences dimmed, the lines between in mono.
        if (/^\s*(```|~~~)/.test(line)) {
            fence = !fence;
            if (k.preview)
                continue;
            html += p("", span(`color:${k.dim};font-family:'${k.mono}';`, line));
            continue;
        }
        if (fence) {
            html += p("", span(`color:${k.text};font-family:'${k.mono}';background-color:${k.codeBack};`, line));
            continue;
        }
        let m;
        if ((m = line.match(/^(#{1,6})(\s+)(.*)$/))) {
            const size = m[1].length === 1 ? k.sizes.h1 : m[1].length === 2 ? k.sizes.h2 : k.sizes.h3;
            const base = `${color}font-size:${size}px;font-weight:${k.strong};`;
            html += p(`margin-top:${Math.round(size * 0.4)}px;`, (k.preview ? "" : span(`color:${k.dim};font-size:${size}px;font-weight:${k.strong};`, m[1] + m[2])) + inline(m[3], k, base));
            continue;
        }
        if ((m = line.match(/^(\s*[-*+]\s+)(\[[ xX]\])(\s+)(.*)$/))) {
            const done = m[2] !== "[ ]";
            const base = done ? `color:${k.dim};text-decoration:line-through;` : color;
            if (k.preview) {
                const indent = m[1].match(/^\s*/)[0];
                html += p("", span(base, indent) + `<a href="task:${n}" style="color:${k.accent};text-decoration:none;">${done ? "☑" : "☐"}</a>` + span(base, " ") + inline(m[4], k, base));
                continue;
            }
            html += p("", span(`color:${k.dim};`, m[1]) + span(`color:${k.accent};font-weight:${k.strong};font-family:'${k.mono}';`, m[2]) + span(base, m[3]) + inline(m[4], k, base));
            continue;
        }
        if ((m = line.match(/^(\s*(?:[-*+]|\d+[.)])\s+)(.*)$/))) {
            const bullet = k.preview && /^\s*[-*+]\s+$/.test(m[1]) ? m[1].replace(/[-*+]/, "•") : m[1];
            html += p("", span(`color:${k.accent};font-weight:${k.strong};`, bullet) + inline(m[2], k, color));
            continue;
        }
        if ((m = line.match(/^(\s*>+\s?)(.*)$/))) {
            const base = `color:${k.dim};font-style:italic;`;
            html += p("", span(`color:${k.accent};font-weight:${k.strong};`, k.preview ? "▎ " : m[1]) + inline(m[2], k, base));
            continue;
        }
        if (/^\s*([-*_])(\s*\1){2,}\s*$/.test(line)) {
            html += p("", span(`color:${k.dim};`, k.preview ? "─".repeat(24) : line));
            continue;
        }
        html += p("", inline(line, k, color));
    }
    return html;
}

// The line holding `pos`: { start, end, text }.
function lineAt(text, pos) {
    const start = text.lastIndexOf("\n", pos - 1) + 1;
    let end = text.indexOf("\n", pos);
    if (end < 0)
        end = text.length;
    return { start: start, end: end, text: text.slice(start, end) };
}

// A task box at `pos` (on its brackets): { at (the position of the mark), done }, or null.
function taskAt(text, pos) {
    const l = lineAt(text, pos);
    const m = l.text.match(/^(\s*[-*+]\s+)\[([ xX])\]/);
    if (!m)
        return null;
    const open = l.start + m[1].length;
    if (pos < open || pos > open + 3)
        return null;
    return { at: open + 1, done: m[2] !== " " };
}

// The link at `pos`: { url } or { note } (a wikilink's name), or null.
function linkAt(text, pos) {
    const l = lineAt(text, pos);
    const off = pos - l.start;
    const patterns = [
        [/\[\[([^\]\n|#]+)(?:[#|][^\]\n]*)?\]\]/g, m => ({ note: m[1].trim() })],
        [/\[([^\]\n]+)\]\(([^)\s]+)\)/g, m => ({ url: m[2] })],
        [/https?:\/\/[^\s<>()]+/g, m => ({ url: m[0] })]
    ];
    for (const [re, f] of patterns) {
        let m;
        while ((m = re.exec(l.text)) !== null)
            if (off >= m.index && off <= m.index + m[0].length)
                return f(m);
    }
    return null;
}

// ── formatting (the editor's right-click menu and Ctrl+B / I / E / K) ──
// Each takes the text and a selection [a, b) and returns { text, a, b }: the new text and
// the selection to keep.

// Bold (**), italic (*), strike (~~), code (`): wraps the selection, or the word at the
// cursor, or unwraps it when it already is. A selection over several lines is done line
// by line (Markdown's marks don't cross lines).
function isWrapped(text, a, b, mark) {
    const m = mark.length;
    if (text.slice(a - m, a) === mark && text.slice(b, b + m) === mark)
        return mark !== "*" || (text[a - m - 1] !== "*" || text.slice(a - 3, a) === "***") && (text[b + m] !== "*" || text.slice(b, b + 3) === "***");
    return false;
}
function wrap(text, a, b, mark) {
    const m = mark.length;
    if (a === b) {
        // The word at the cursor, or an empty pair to type into.
        let s = a, e = b;
        while (s > 0 && /[\wÀ-￿]/.test(text[s - 1]))
            s--;
        while (e < text.length && /[\wÀ-￿]/.test(text[e]))
            e++;
        if (s === e) {
            if (isWrapped(text, a, b, mark))
                return { text: text.slice(0, a - m) + text.slice(b + m), a: a - m, b: a - m };
            return { text: text.slice(0, a) + mark + mark + text.slice(b), a: a + m, b: a + m };
        }
        const r = wrap(text, s, e, mark);
        const off = a - s;
        return { text: r.text, a: r.a + off, b: r.a + off };
    }
    if (text.slice(a, b).includes("\n")) {
        // Line by line, from the last so earlier positions stay put.
        // The whole lines the selection touches, past their indent and marker.
        const start = text.lastIndexOf("\n", a - 1) + 1;
        const lines = [];
        let s = start;
        while (s <= b) {
            let e = text.indexOf("\n", s);
            if (e < 0)
                e = text.length;
            const line = text.slice(s, e);
            const lead = line.match(/^(\s*(?:#{1,6}\s+|>\s?|(?:[-*+]|\d+[.)])\s+(?:\[[ xX]\]\s+)?)?)/)[1].length;
            const trail = line.length - line.trimEnd().length;
            if (s + lead < e - trail)
                lines.push([s + lead, e - trail]);
            if (e >= b)
                break;
            s = e + 1;
        }
        const all = lines.every(([s, e]) => wrapped(text, s, e, mark));
        let t = text, end = text.indexOf("\n", b) < 0 ? text.length : text.indexOf("\n", b);
        for (let i = lines.length - 1; i >= 0; i--) {
            const [s, e] = lines[i];
            const before = t.length;
            if (all)
                t = unwrapRange(t, s, e, mark);
            else if (!wrapped(t, s, e, mark))
                t = t.slice(0, s) + mark + t.slice(s, e) + mark + t.slice(e);
            end += t.length - before;
        }
        return { text: t, a: start, b: end };
    }
    if (isWrapped(text, a, b, mark))
        return { text: text.slice(0, a - m) + text.slice(a, b) + text.slice(b + m), a: a - m, b: b - m };
    const sel = text.slice(a, b);
    if (sel.length > m * 2 && sel.startsWith(mark) && sel.endsWith(mark))
        return { text: text.slice(0, a) + sel.slice(m, -m) + text.slice(b), a: a, b: b - m * 2 };
    return { text: text.slice(0, a) + mark + sel + mark + text.slice(b), a: a + m, b: b + m };
}
// A stretch [s, e) inside the marks, or holding them at its ends.
function wrapped(text, s, e, mark) {
    const sel = text.slice(s, e);
    return isWrapped(text, s, e, mark) || sel.length > mark.length * 2 && sel.startsWith(mark) && sel.endsWith(mark);
}
function unwrapRange(text, s, e, mark) {
    const m = mark.length;
    if (isWrapped(text, s, e, mark))
        return text.slice(0, s - m) + text.slice(s, e) + text.slice(e + m);
    return text.slice(0, s) + text.slice(s + m, e - m) + text.slice(e);
}
// Which marks the selection (or the cursor) sits in: { "**": true, … }, for the menu.
function marksAt(text, a, b) {
    const out = {};
    for (const mark of ["**", "*", "~~", "`"]) {
        if (a !== b) {
            out[mark] = wrapped(text, a, b, mark);
            continue;
        }
        // The cursor inside a marked stretch on its line.
        const l = lineAt(text, a);
        const re = { "**": /\*\*(?=\S)[^\n]*?\S\*\*/g, "*": /(?<!\*)\*(?=[^\s*])[^\n*]*?[^\s*]\*(?!\*)/g, "~~": /~~(?=\S)[^\n]*?\S~~/g, "`": /`[^`\n]+`/g }[mark];
        let m;
        out[mark] = false;
        while ((m = re.exec(l.text)) !== null)
            if (a - l.start > m.index && a - l.start < m.index + m[0].length)
                out[mark] = true;
    }
    return out;
}

// A link: the selection becomes [selection](), the cursor in the (); a selected address
// becomes [](address), the cursor in the []; nothing selected adds [](), the cursor in [].
function link(text, a, b) {
    const sel = text.slice(a, b);
    if (/^https?:\/\/\S+$/.test(sel))
        return { text: text.slice(0, a) + "[](" + sel + ")" + text.slice(b), a: a + 1, b: a + 1 };
    if (sel === "")
        return { text: text.slice(0, a) + "[]()" + text.slice(b), a: a + 1, b: a + 1 };
    const at = a + 1 + sel.length + 2;
    return { text: text.slice(0, a) + "[" + sel + "]()" + text.slice(b), a: at, b: at };
}

// The kind of a line: p, h1…h6, bullet, number, task, quote.
const PREFIX = /^(\s*)(#{1,6}\s+|>+\s?|(?:[-*+]|\d+[.)])\s+(?:\[[ xX]\]\s+)?)?/;
function kindOf(line) {
    const m = line.match(PREFIX);
    const p = m[2] ?? "";
    if (p === "")
        return "p";
    if (p[0] === "#")
        return "h" + p.trim().length;
    if (p[0] === ">")
        return "quote";
    if (/\[[ xX]\]/.test(p))
        return "task";
    return /^\d/.test(p) ? "number" : "bullet";
}
// The kind of the line at the cursor, for the menu.
function blockAt(text, pos) {
    return kindOf(lineAt(text, pos).text);
}
// Every line the selection touches becomes `kind`; lists, tasks and quotes toggle off
// when they all already are. Indents stay.
function setBlock(text, a, b, kind) {
    const s0 = text.lastIndexOf("\n", a - 1) + 1;
    let e0 = text.indexOf("\n", Math.max(b - (b > a && text[b - 1] === "\n" ? 1 : 0), s0));
    if (e0 < 0)
        e0 = text.length;
    const lines = text.slice(s0, e0).split("\n");
    if (["bullet", "number", "task", "quote"].includes(kind) && lines.every(l => l.trim() === "" || kindOf(l) === kind))
        kind = "p";
    let n = 0;
    const map = [];   // per line: [old start, old prefix end, delta]
    let pos = s0, delta = 0;
    const out = lines.map(l => {
        const m = l.match(PREFIX);
        const indent = m[1], old = m[2] ?? "";
        if (l.trim() === "" && lines.length > 1) {
            map.push([pos, pos + l.length, delta, delta]);
            pos += l.length + 1;
            return l;
        }
        n++;
        const neu = kind === "p" ? "" : kind[0] === "h" ? "#".repeat(+kind.slice(1)) + " " : kind === "quote" ? "> " : kind === "task" ? "- [ ] " : kind === "number" ? n + ". " : "- ";
        const d = neu.length - old.length;
        map.push([pos, pos + indent.length + old.length, delta, delta + d]);
        pos += l.length + 1;
        delta += d;
        return indent + neu + l.slice(indent.length + old.length);
    });
    const at = p => {
        if (p < s0)
            return p;
        if (p > e0)
            return p + delta;
        for (let i = map.length - 1; i >= 0; i--) {
            const [st, pe, before, after] = map[i];
            if (p >= st)
                return p < pe ? st + before + (pe - st) + (after - before) : p + after;
        }
        return p;
    };
    return { text: text.slice(0, s0) + out.join("\n") + text.slice(e0), a: at(a), b: at(b) };
}

// A code block: fences around the lines the selection touches, or off when they're
// already fenced.
function codeBlock(text, a, b) {
    const s = text.lastIndexOf("\n", a - 1) + 1;
    let e = text.indexOf("\n", b);
    if (e < 0)
        e = text.length;
    const before = text.lastIndexOf("\n", s - 2) + 1;
    const prev = s > 0 ? text.slice(before, s - 1) : null;
    const nextEnd = text.indexOf("\n", e + 1) < 0 ? text.length : text.indexOf("\n", e + 1);
    const next = e < text.length ? text.slice(e + 1, nextEnd) : null;
    if (prev !== null && next !== null && /^\s*```/.test(prev) && /^\s*```\s*$/.test(next))
        return { text: text.slice(0, before) + text.slice(s, e) + text.slice(nextEnd), a: a - (s - before), b: b - (s - before) };
    return { text: text.slice(0, s) + "```\n" + text.slice(s, e) + "\n```" + text.slice(e), a: a + 4, b: b + 4 };
}
