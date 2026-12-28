# Helping with aidu

## An app is missing

[Open an issue](https://github.com/Suman085/aidu/issues/new/choose) with the app's name and the folders it uses. This shows how big a folder is:

```sh
du -sh ~/.example
```

Please check that only this app uses the folder. Leave out the names of your projects and anything else that is private.

Every app aidu knows is a few lines in [KnownApps.swift](Sources/AiduCore/KnownApps.swift), if you'd like to see how one looks.

## Something is wrong

Say what aidu showed and what you expected. The output of `aidu <app>` helps, but it names your folders, so look it over before you post it.

## Changing the code

```sh
swift test          # the unit tests
Scripts/check.sh    # runs the program itself: in a terminal, in a pipe, and with writing and network forbidden
```

A few rules keep aidu what it is:

- It never deletes, changes or writes anything, and never connects to anything.
- It doesn't open people's conversations, code or models. Names and sizes are enough.
- It has no dependencies beyond macOS.
- A note under a size says what the files are and what someone would lose. If there is an official way to remove them, it names that.
