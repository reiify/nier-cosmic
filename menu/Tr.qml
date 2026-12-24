pragma Singleton
import Quickshell
import Quickshell.Io
import QtQuick

// The interface in the user's language. The English text is the key; i18n/<language>.json holds the translations, and what is
// missing there stays English. Names of programs, windows and files never come through here.
QtObject {
    id: root
    readonly property var languages: [["en", "English"], ["ru", "Русский"], ["ja", "日本語"], ["ko", "한국어"], ["zh-Hans", "简体中文"], ["zh-Hant", "繁體中文"],
                                      ["es", "Español"], ["fr", "Français"], ["it", "Italiano"], ["de", "Deutsch"]]
    readonly property string system: pick(Quickshell.env("NIER_LANG") || Quickshell.env("LC_ALL") || Quickshell.env("LC_MESSAGES") || Quickshell.env("LANG") || "")
    readonly property string lang: Registry.lang !== "" ? Registry.lang : system
    readonly property var locale: Qt.locale(({ "zh-Hans": "zh_CN", "zh-Hant": "zh_TW" })[lang] || lang)
    property var table: ({})
    property var file: FileView { blockLoading: true; printErrors: false }
    onLangChanged: load()
    Component.onCompleted: load()

    function pick(l) {
        if (/^zh/i.test(l)) return /TW|HK|MO|Hant/i.test(l) ? "zh-Hant" : "zh-Hans"
        var c = l.split(/[_.@-]/)[0].toLowerCase()
        return languages.some(x => x[0] === c) ? c : "en"
    }
    function load() {
        if (lang === "en") { table = ({}); return }
        file.path = Quickshell.shellPath("i18n/" + lang + ".json")
        try { table = JSON.parse(file.text()) } catch (e) { table = ({}) }
    }

    // a list holds the forms for 1, 2-4 and 5 or more, as Russian needs them
    function form(x, n) {
        if (typeof x === "string") return x
        var a = n % 10, b = n % 100
        return a === 1 && b !== 11 ? x[0] : a >= 2 && a <= 4 && (b < 12 || b > 14) ? x[1] : x[2]
    }
    function t(s) { var x = table[s]; return x === undefined ? s : form(x, 1) }
    // texts with numbers in them, also what the scripts print: "3 packages, 1 security" is looked up as "{} packages" and "{} security"
    function row(s) {
        s = String(s)
        if (lang === "en" || s === "") return s
        var lead = /^ */.exec(s)[0], core = s.substring(lead.length)
        if (table[core] !== undefined) return lead + t(core)
        var nums = core.match(/\d+(?:[.,:]\d+)*/g)
        if (nums) {
            var x = table[core.replace(/\d+(?:[.,:]\d+)*/g, "{}")]
            if (x !== undefined) { var i = 0; return lead + form(x, parseInt(nums[0])).replace(/\{\}/g, () => nums[i++]) }
        }
        for (var sep of ["  \u00b7  ", ", "]) if (core.indexOf(sep) > 0) return lead + core.split(sep).map(p => row(p)).join(sep)
        return s
    }

    // As in the Japanese version of the game: tabs and titles stay English there, with the translation small beside the title.
    readonly property bool englishTabs: table["@englishTabs"] === true
    function tab(label) { return englishTabs ? label : t(label) }
    function beside(label) { return englishTabs ? t(label) : "" }
}
