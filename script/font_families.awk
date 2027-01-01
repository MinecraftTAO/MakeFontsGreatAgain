# BusyBox awk. Tokenize the module's familyset and ROM customization files.
# Keep all original XML outside changed <font> nodes, including comments.
BEGIN {
    if (mode == "single") {
        # Both static and variable standalone faces can use a static replacement.
        exit (inspect(path, 0) == "?" ? 1 : 0)
    }
    if (mode == "repair") {
        while ((rc = (getline path < manifest)) > 0) {
            name = path
            sub(/^.*\//, "", name)
            files[name] = path   # module overlay listed last
        }
        if (rc < 0) fail("Cannot open font manifest")
        close(manifest)
    }
    RS = "<"
}
function attr(s, key,    x) {
    if (!match(s, "[[:space:]]" key "[[:space:]]*=[[:space:]]*[\"'][^\"']*[\"']")) return ""
    x = substr(s, RSTART, RLENGTH - 1)
    sub(/^[^"']*["']/, "", x)
    return x
}
function fail(s) { print s > "/dev/stderr"; failed = 1; exit 1 }

# Only read the directory and the axis records, not the glyph data. Byte
# offsets are zero-based, big endian. Never interpolate XML in shell commands.
function readbytes(path, off, size,    cmd,line,n,i,k,v) {
    if (path !~ /^[-a-zA-Z0-9_.+\/]+$/) fail("Unexpected font path: " path)
    cmd = "od -An -v -tu1 -j " sprintf("%.0f", off) " -N " size " '" path "'"
    n = 0
    while ((cmd | getline line) > 0) {
        k = split(line, v, " ")
        for (i = 1; i <= k; i++) if (v[i] != "") byte[n++] = v[i] + 0
    }
    if (close(cmd) != 0 || !n) fail("Cannot read SFNT: " path)
    return n
}
function u16(p) { return byte[p]*256 + byte[p+1] }
function u32(p) { return u16(p)*65536 + u16(p+2) }
function tag(p) { return sprintf("%c%c%c%c",byte[p],byte[p+1],byte[p+2],byte[p+3]) }
function inspect(path, face,    n,p,count,off,len,start,stride,i,j,t,a,s) {
    n = readbytes(path, 0, 2048)
    if (tag(0) == "ttcf") {
        if (mode == "single") return "?"
        if (face >= u32(8) || 16+4*face > n) return "?"
        n = readbytes(path, u32(12+4*face), 2048)
    }
    if (n < 12 || (u32(0) != 65536 && tag(0) != "OTTO" && tag(0) != "true")) return "?"
    count = u16(4)
    if (!count || 12+16*count > n) return "?"
    if (mode == "single") {
        # Reject truncated tables and bogus directories before accepting either kind.
        for (p = 12; p < 12+16*count; p += 16) {
            t = tag(p); off = u32(p+8); len = u32(p+12)
            if (t in tables || off < 12+16*count || off+len > filesize) return "?"
            tables[t] = len
        }
        if (tables["head"] < 54 || tables["maxp"] < 6 || tables["cmap"] < 4 ||
            !(tables["CFF "] || tables["CFF2"] || (tables["glyf"] && tables["loca"]))) return "?"
    }
    for (p = 12; p < 12+16*count; p += 16) {
        if (tag(p) != "fvar") continue
        off = u32(p+8); len = u32(p+12)
        n = readbytes(path, off, 2048)
        if (n < 16 || u16(0) != 1) return "?"
        start = u16(4); count = u16(8); stride = u16(10)
        if (!count || stride < 20 || start+count*stride > n || start+count*stride > len) return "?"
        # Canonical order: identical sets can have different fvar axis order.
        for (i = 0; i < count; i++) {
            t = tag(start+i*stride)
            for (j = i; j > 0 && a[j-1] > t; j--) a[j] = a[j-1]
            a[j] = t
        }
        s = ":"
        for (i = 0; i < count; i++) s = s a[i] ":"
        return s
    }
    return "static"
}
function repair(g,    i,key,first,diff,reg,bold,total,keep,stem,w) {
    # The same file/index always has the same axes. Skip single-face groups.
    for (i = 1; i <= nf; i++) if (group[i] == g && file[i] in files) {
        key = file[i] SUBSEP face[i]
        if (!first) first = key
        if (first != key) diff = 1
    }
    if (!diff) return
    first = ""; diff = 0
    for (i = 1; i <= nf; i++) if (group[i] == g && file[i] in files) {
        key = file[i] SUBSEP face[i]
        if (!(key in cache)) cache[key] = inspect(files[file[i]], face[i])
        sig[i] = cache[key]
        if (sig[i] == "?") sig[i] = "unknown:" key
        if (!first) first = sig[i]
        if (first != sig[i]) diff = 1
        total++
        # Never let a later italic 400 displace the regular face on an axis conflict.
        if (!keep || (weight[i] == 400 && (weight[keep] != 400 || style[i] == "normal"))) keep = i
        if (weight[i] == 400 && file[i] ~ /-Regular\.[ot]tf$/ && sig[i] ~ /:wght:/) reg = i
        if (weight[i] == 700 && sig[i] == "static") bold = i
    }
    if (!diff) return
    stem = file[reg]; sub(/-Regular\./, "-Bold.", stem)
    if (total == 2 && reg && bold && file[bold] == stem && style[reg] == style[bold] &&
        body[reg] !~ /<axis[[:space:]]/ && header[reg] !~ /supportedAxes/) {
        # Reuse Regular's postScriptName/index, not the old Bold metadata.
        for (i = 1; i <= nf; i++) if (i == reg || i == bold) {
            w = weight[i]
            body[i] = header[reg]
            sub(/[[:space:]]weight[[:space:]]*=[[:space:]]*["'][0-9]+["']/, " weight=\"" w "\"", body[i])
            if (!attr(body[i], "weight")) sub(/>$/, " weight=\"" w "\">", body[i])
            body[i] = body[i] file[reg] "<axis tag=\"wght\" stylevalue=\"" w "\"/></font>"
        }
        print "VF 400/700: " file[reg] " fallbackFor=" (g == "" ? "default" : g) >> logpath
    } else {
        # Unknown pairing or incompatible VFs: retain one coherent axis set.
        for (i = 1; i <= nf; i++) if (group[i] == g && file[i] in files && sig[i] != sig[keep]) {
            print "Fallback: keep " file[keep] ", omit " file[i] " fallbackFor=" (g == "" ? "default" : g) >> logpath
            body[i] = ""
        }
    }
}

# Plan all related OEM files together. Propagate exclusions through shared
# members so a Clock or unsupported collection is never half replaced.
function plan(    i,f,changed,k) {
    do {
        changed = 0
        for (i = 1; i <= edges; i++) {
            f = member[i]; k = family[i]
            if (selected[f] && !wanted[k]) { wanted[k] = 1; changed = 1 }
            if (wanted[k] && !selected[f]) { selected[f] = 1; changed = 1 }
            if (blocked[f] && !skip[k]) { skip[k] = 1; changed = 1 }
            if (skip[k] && !blocked[f]) { blocked[f] = 1; changed = 1 }
        }
    } while (changed)
    for (f in selected) if (selected[f] && (!protect || blocked[f]) && f ~ /^[-a-zA-Z0-9_.+]+\.[ot]tf$/) printf "%s%s ", (blocked[f] ? "-" : "+"), f
}
NR == 1 { if (mode == "repair") printf "%s", $0; next }
{
    raw = "<" $0
    if ($0 ~ /^!--/) comment = 1
    if (comment) {
        if ($0 ~ /-->/) comment = 0
    } else if ($0 ~ /^family[[:space:]>]/) {
        fam++; nf = 0; inside = 1
        if (mode == "plan" && tolower(attr($0, "name")) ~ /clock/) skip[fam] = 1
    } else if (inside && $0 ~ /^font[[:space:]>]/) {
        nf++; inFont = 1
        pos = index(raw, ">")
        header[nf] = substr(raw, 1, pos)
        file[nf] = substr(raw, pos+1)
        sub(/^[[:space:]]+/, "", file[nf]); sub(/[[:space:]]+$/, "", file[nf])
        group[nf] = attr(header[nf], "fallbackFor")
        weight[nf] = attr(header[nf], "weight") + 0
        if (!weight[nf]) weight[nf] = 400
        style[nf] = attr(header[nf], "style")
        if (!style[nf]) style[nf] = "normal"
        face[nf] = attr(header[nf], "index") + 0
        body[nf] = tail[nf] = ""
        if (mode == "plan") {
            f = file[nf]; member[++edges] = f; family[edges] = fam
            if (f ~ /^(Roboto|GoogleSans|ProductSans|Sys|Inter|DroidSans)/) selected[f] = 1
            if (tolower(f) ~ /clock/ || f !~ /^[-a-zA-Z0-9_.+]+\.[ot]tf$/ || face[nf]) blocked[f] = 1
        }
    } else if (inFont && $0 ~ /^\/font[[:space:]>]/) {
        inFont = 0; pos = index(raw, ">")
        body[nf] = body[nf] substr(raw, 1, pos); tail[nf] = substr(raw, pos+1)
        next
    } else if ($0 ~ /^\/family[[:space:]>]/) {
        if (inFont) fail("Unclosed font")
        if (mode == "repair") {
            for (i = 1; i <= nf; i++) if (seen[group[i]] != fam) {
                seen[group[i]] = fam; repair(group[i])
            }
            for (i = 1; i <= nf; i++) printf "%s%s", body[i], tail[i]
        }
        inside = 0
    }
    if (mode == "repair") {
        if (inFont) body[nf] = body[nf] raw
        else if (inside && nf) tail[nf] = tail[nf] raw
        else printf "%s", raw
    }
}
END {
    if (mode == "single") exit
    if (failed || inside || inFont || comment) exit 1
    if (mode == "plan") plan()
    else if (!fam) exit 1
}
