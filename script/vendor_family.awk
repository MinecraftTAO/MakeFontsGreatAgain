# Limited familyset scanner. Preserve every original byte; reject unsupported syntax.
# XML 1.0 cannot contain this separator, so even files without a final LF round-trip.
BEGIN { RS = "\034" }
function reject() { bad = 1; exit 1 }
function attributes(s,    key,q,n) {
    delete attrs
    while (s !~ /^[[:space:]]*$/) {
        if (!match(s, /^[[:space:]]+[A-Za-z_:][-A-Za-z0-9_.:]*/)) reject()
        key = substr(s, 1, RLENGTH); sub(/^[[:space:]]+/, "", key)
        s = substr(s, RLENGTH+1)
        if (key in attrs || !sub(/^[[:space:]]*=[[:space:]]*/, "", s)) reject()
        q = substr(s,1,1)
        if (q != "\"" && q != "'") reject()
        s = substr(s,2); n = index(s,q)
        if (!n) reject()
        attrs[key] = substr(s,1,n-1); s = substr(s,n+1)
    }
}
{
    marker = "<!-- MFGA:zh-Hans -->"
    if (NR != 1 || index($0,marker)) reject()
    rest = $0
    while ((i = index(rest,"<"))) {
        if (!depth && substr(rest,1,i-1) ~ /[^[:space:]]/) reject()
        if (candidate && depth == 3 && stack[depth] == "font") text = text substr(rest,1,i-1)
        rest = substr(rest,i)
        if (substr(rest,1,4) == "<!--") {
            n = index(rest,"-->"); if (!n) reject()
            rest = substr(rest,n+3); continue
        }
        if (!root && rest ~ /^<\?xml[[:space:]]/) {
            n = index(rest,"?>"); if (!n) reject()
            rest = substr(rest,n+2); continue
        }
        pos = length($0)-length(rest)+1
        n = index(rest,">"); if (!n) reject()
        tag = substr(rest,2,n-2); rest = substr(rest,n+1)
        if (index(tag,"<")) reject()
        if (sub(/^\//,"",tag)) {
            sub(/[[:space:]]+$/,"",tag)
            if (!depth || stack[depth] != tag) reject()
            if (candidate && depth == 3 && tag == "font") {
                sub(/^[[:space:]]+/, "", text); sub(/[[:space:]]+$/, "", text)
                # Older module templates have no marker. Do not stack on their numeric faces.
                if (text ~ /^(200|300|400|700)\.ttf$/) reject()
                if (text !~ /^[-A-Za-z0-9_.+]+\.[ot]t[fc]$/) candidate = 0
                else hasfont = 1
            }
            if (depth == 2 && candidate && hasfont && !target) target = candidate
            depth--; continue
        }
        empty = sub(/\/$/,"",tag)
        if (!match(tag,/^[A-Za-z_:][-A-Za-z0-9_.:]*/)) reject()
        name = substr(tag,1,RLENGTH); attributes(substr(tag,RLENGTH+1))
        if (!depth) {
            if (root || name != "familyset" || ("xmlns" in attrs)) reject()
            root = 1
        } else if (depth == 1) {
            candidate = 0; hasfont = 0
            if (name == "family" && attrs["lang"] == "zh-Hans" && !("fallbackFor" in attrs) &&
                !("name" in attrs) && !("variant" in attrs) && !("xmlns" in attrs)) candidate = pos
        } else if (candidate) {
            if ("fallbackFor" in attrs || "variant" in attrs) candidate = 0
            if (depth == 2) {
                text = ""
                if (name != "font" || empty) candidate = 0
            } else if (depth != 3 || name != "axis") candidate = 0
        }
        if (!empty) stack[++depth] = name
    }
    if (depth || !target || rest ~ /[^[:space:]]/) reject()
    block = marker "\n<family lang=\"zh-Hans\">\n"
    for (w=100; w<=900; w+=100) {
        file = (w<300 ? 200 : w<400 ? 300 : w<600 ? 400 : 700) ".ttf"
        block = block "    <font weight=\"" w "\" style=\"normal\">" file "</font>\n"
    }
    result = substr($0,1,target-1) block "</family>\n" substr($0,target)
    if (verify != "") {
        if ((getline actual < verify) != 1 || actual != result || (getline actual < verify) != 0) reject()
        close(verify)
    } else printf "%s", result
}
END { if (bad || NR != 1) exit 1 }
