# aidu

See what AI takes on your Mac's disk: Claude, ChatGPT, Cursor, Ollama and 66 more, part by part.

<img src="docs/aidu.svg" width="720" alt="aidu in a terminal. AI takes 58.9 GB on this Mac, 12% of its disk: Claude 30.1 GB, Antigravity 8.9 GB, Apple Intelligence 7.7 GB, ChatGPT and Codex 4.8 GB, Hugging Face 3.9 GB, OpenCode 1.7 GB, rembg 972 MB, and 5 more 767 MB. 6.6 GB of it is caches and temporary files.">

It's `du` for AI. It only looks: it never deletes or changes anything, and it never goes online.

## Install

```sh
brew install suman085/tap/aidu
```

Or download it from the [latest release](https://github.com/Suman085/aidu/releases/latest), signed and notarized. Or build it yourself, with Xcode 16 or later:

```sh
git clone https://github.com/Suman085/aidu
cd aidu
swift run -c release aidu
```

It needs macOS 15 or later, on Apple silicon or Intel.

## Use

| Command | What you get |
| --- | --- |
| `aidu` | What each app takes |
| `aidu claude` | One app, part by part: what it is, where it is and what can go |
| `aidu --all` | Every app, part by part |
| `aidu --json` | The same for scripts and agents, with sizes in bytes |
| `aidu --share` | A few lines to post, with nothing but app names and sizes |

This is the start of what `aidu claude` says on my Mac:

```
Claude takes 30.1 GB.

  12.5 GB  Virtual machine
           The small Linux computer that Cowork runs code in. To delete it,
           choose Help › Troubleshooting › Delete Cowork VM Bundle and Restart
           in the Claude app. Files kept only inside it are lost, and Claude
           downloads it again when it needs it.
           ~/Library/Application Support/Claude/vm_bundles

   5.9 GB  Claude Code conversations
           Claude Code deletes them once they're 30 days old, except those from
           the Claude app, which stay until you delete them. To give those a
           limit too, ask Claude to set desktopSessionCleanupPeriodDays in your
           settings.
           ~/.claude/projects

   5.4 GB  Temporary files
           What Claude Code made while it worked. macOS removes what hasn't been
           used for a few days.
           /private/tmp/claude-501
```

You can also ask a coding agent: "Run `aidu --json` and tell me what I could delete to free 10 GB." Every part comes with a note on what it is and what you'd lose.

## What it counts

- The apps, their command-line tools from Homebrew, and their add-ons in VS Code, Cursor and similar editors.
- What they keep: conversations, caches, virtual machines, worktrees, browser profiles, logs.
- Models you downloaded with Ollama, LM Studio, Hugging Face, Whisper and others, by name.
- Apple Intelligence's models, if macOS says how much they take.

Every file counts once. Files that share their space on disk, as copies on a Mac often do, count for their part of it, so the total is what your disk really holds.

If you moved a folder, aidu follows links and these settings: `CLAUDE_CONFIG_DIR`, `CODEX_HOME`, `OLLAMA_MODELS`, `LLAMA_CACHE`, `HF_HOME`, `HF_HUB_CACHE` and `TORCH_HOME`.

### What it leaves out

- Worktrees and packages inside your own projects, even if an agent made them.
- VS Code itself, and browsers with AI built in. Most of what they keep has nothing to do with AI.
- Command-line tools installed with npm or pip. What they keep in your home folder is counted.
- Folders on another disk, and what Draw Things and MacWhisper from the App Store keep. macOS shows that only to programs with Full Disk Access, so aidu leaves it alone unless your terminal has it. Either way, it tells you.

### The apps it knows

**Assistants and coding agents:** Claude (with Claude Code and Cowork), ChatGPT and Codex, Gemini, Antigravity, Cursor, Windsurf, Trae, Kiro, OpenCode, GitHub Copilot, Cline, Roo Code, Kilo Code, Continue, Goose, Factory, Conductor, Grok Build, Aider, Crush, Qwen Code, Kimi Code, Pi, Mistral Vibe, Hermes Agent, OpenClaw, Qoder, CodeBuddy, Void, T3 Code, Nimbalyst, Perplexity, Cherry Studio, Chatbox

**Models on your Mac:** Ollama, LM Studio, Hugging Face, llama.cpp, Docker Model Runner, Jan, GPT4All, Msty, AnythingLLM, Open WebUI, Osaurus, Apple Intelligence, Chrome's AI models

**Pictures and speech:** DiffusionBee, Draw Things, Mochi Diffusion, Upscayl, MacWhisper, superwhisper, Wispr Flow, VoiceInk, Handy, Aqua Voice, Willow Voice

**What Python programs download:** Whisper, PyTorch, Keras, ModelScope, Kaggle, LlamaIndex, Chroma, rembg, EasyOCR, InsightFace, Docling, PaddlePaddle

Is one missing, or is a number wrong? [Open an issue](https://github.com/Suman085/aidu/issues/new/choose). The folders an app uses are all I need to add it.

## What it does on your Mac

It reads the names and sizes of the files AI apps keep. It doesn't open your conversations, your code or the models. The only files it opens are the lists in which Ollama and LM Studio keep track of their models, and the file in each app that says which app it is.

It has no code to delete, write or connect. You don't have to take my word for that. This has macOS forbid all three, and you get the same answer:

```sh
sandbox-exec -p '(version 1) (allow default) (deny network*) (deny file-write*)' aidu | cat
```

[Every change to aidu is checked that way](.github/workflows/check.yml).

For Apple Intelligence it asks macOS through a framework that Apple doesn't document. It does that in a separate process, so if an update to macOS breaks it, you still get the rest.

## Who makes it

I'm Suman Maharjan. I also make [Mopup](https://mopup.online/?ref=aidu), a paid Mac app that cleans up what aidu finds, and the rest of a full disk. aidu is free and works without it.

aidu isn't made by or connected with any of the companies whose apps it measures. It is free software under the [GNU General Public License, version 3](LICENSE).
