# Translations

One file per language: the English text is the key, the translation the value. A text that is missing stays English.

```sh
menu/i18n/check.py          # what is missing, unknown or has a wrong {}
menu/i18n/check.py --list   # every text, grouped by where it appears and how long it may be
```

- `{}` stands for a number and has to stay. Where a language needs several forms, the value is a list of three: for 1, for 2-4,
  for 5 and more (Russian).
- Texts in capitals are names of rows or keys: keep them in capitals where the script has them, and short.
- The game speaks tersely, like a machine to its operator. So does this.
- `"@englishTabs": true` keeps tabs and titles English and puts the translation small beside the title, as in the Japanese
  version of the game.

A new language also needs a line in `languages` in `../Tr.qml` and its code in `../nier-menu`. The first translations were made by
a language model, not by native speakers. Corrections are very welcome.
