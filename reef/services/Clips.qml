pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import qs.theme

// The latest screenshots and recordings (Dive's Clips card): listed, with a still for each
// video, only while something holds the list (hold / release). Each can be copied, trimmed
// (videos: a range kept as a new file next to it, with ffmpeg; the original is never
// touched) or moved to the trash (gio trash, never deleted).
Singleton {
    id: root

    // [{ path, name, video, time, thumb }], newest first
    property var items: []
    readonly property int count: Tokens.diveClips
    readonly property string thumbDir: Config.cacheDir + "/clips"

    property int _users: 0
    function hold() {
        _users++;
        refresh();
    }
    function release() {
        _users = Math.max(0, _users - 1);
    }

    function refresh() {
        if (_users > 0 && !lister.running)
            lister.running = true;
    }

    // Newest files of both folders; a still for each video that has none yet.
    Process {
        id: lister
        command: ["sh", "-c", `
shots="$1"; recs="$2"; thumbs="$3"; n="$4"; mkdir -p "$thumbs"
find "$shots" "$recs" -maxdepth 1 -type f \\( -iname '*.png' -o -iname '*.jpg' -o -iname '*.mp4' -o -iname '*.mkv' -o -iname '*.webm' \\) -printf '%T@\\t%p\\n' 2>/dev/null | sort -rn | head -n "$n" |
while IFS="$(printf '\\t')" read -r t p; do
    case "$p" in *.png|*.PNG|*.jpg|*.JPG) th="$p" ;;
    *) th="$thumbs/$(printf '%s' "$p" | md5sum | cut -c1-16).jpg"
       [ -s "$th" ] || ffmpeg -nostdin -loglevel error -y -ss 1 -i "$p" -frames:v 1 -vf scale=320:-2 "$th" </dev/null >/dev/null 2>&1 \\
         || ffmpeg -nostdin -loglevel error -y -i "$p" -frames:v 1 -vf scale=320:-2 "$th" </dev/null >/dev/null 2>&1 ;;
    esac
    printf '%s\\t%s\\t%s\\n' "$t" "$p" "$th"
done`, "reef-clips", Screenshot.folder, Recording.folder, root.thumbDir, String(root.count)]
        stdout: StdioCollector {
            onStreamFinished: root.items = text.split("\n").filter(l => l.includes("\t")).map(l => {
                const [t, path, thumb] = l.split("\t");
                return { path: path, name: path.split("/").pop(), video: !/\.(png|jpe?g)$/i.test(path), time: Number(t) * 1000, thumb: thumb };
            })
        }
    }

    // Copy: an image as the image, a video as its file (for file managers and chats).
    function copy(item) {
        if (!item)
            return;
        Quickshell.execDetached(["sh", "-c", item.video
            ? 'printf "file://%s\\n" "$1" | wl-copy --type text/uri-list'
            : 'wl-copy --type image/png < "$1"', "reef-clip-copy", item.path]);
        Toasts.show({ text: item.video ? I18n.tr("Copied the clip") : I18n.tr("Copied the screenshot"), icon: "content_copy" });
    }

    function trash(item) {
        if (!item)
            return;
        trasher.command = ["gio", "trash", item.path];
        trasher.running = true;
    }
    Process {
        id: trasher
        onExited: code => {
            Toasts.show({ text: code === 0 ? I18n.tr("Moved to the trash") : I18n.tr("Couldn't move it to the trash"), icon: "delete" });
            root.refresh();
        }
    }

    // A video's length in seconds, for the trim range.
    property real duration: 0
    function probe(item) {
        duration = 0;
        if (!item?.video)
            return;
        prober.command = ["ffprobe", "-v", "error", "-show_entries", "format=duration", "-of", "default=nw=1:nk=1", item.path];
        prober.running = true;
    }
    Process {
        id: prober
        stdout: StdioCollector {
            onStreamFinished: root.duration = Number(text.trim()) || 0
        }
    }

    // Keep from..to (seconds) of a video as "<name>-trim.<ext>" (a number added if taken).
    property bool trimming: false
    function trim(item, from, to) {
        if (!item?.video || to - from < 0.5 || trimmer.running)
            return;
        trimming = true;
        trimmer.command = ["sh", "-c", `in="$1"; a="$2"; b="$3"; base="\${in%.*}"; ext="\${in##*.}"; out="$base-trim.$ext"; i=2
while [ -e "$out" ]; do out="$base-trim-$i.$ext"; i=$((i+1)); done
ffmpeg -nostdin -loglevel error -ss "$a" -to "$b" -i "$in" -c copy "$out.part.$ext" && mv "$out.part.$ext" "$out"`,
            "reef-clip-trim", item.path, from.toFixed(2), to.toFixed(2)];
        trimmer.running = true;
    }
    Process {
        id: trimmer
        onExited: code => {
            root.trimming = false;
            Toasts.show({ text: code === 0 ? I18n.tr("Saved the trimmed clip") : I18n.tr("Couldn't trim the clip"), icon: "content_cut" });
            root.refresh();
        }
    }
}
