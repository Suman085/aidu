import Darwin

/// An AI app, command-line tool or library, and everywhere it keeps things.
///
/// The folders come from Homebrew's uninstallers and from the apps' own code and documentation,
/// looked up in December 2026. Browsers with AI built in, and editors that only offer it as an
/// add-on, aren't here: most of what they keep has nothing to do with AI.
public struct KnownApp: Sendable {
    /// A folder or a few that deserve a line of their own.
    struct Part: Sendable {
        let kind: Report.Kind
        let title: String
        let note: String
        var folders: [String] = []
    }

    public let id: String
    public let name: String
    /// What else people may call it, such as "codex" for ChatGPT.
    var aliases: [String] = []
    /// The identifiers of its app, whose size counts too. The usual Library folders named after
    /// them are its own as well, without being listed.
    var bundleIDs: [String] = []
    /// From the home folder. A `*` at the end stands for any ending. A folder inside another app's
    /// belongs to the one that names it.
    var folders: [String] = []
    /// Its names in Homebrew.
    var homebrew: [String] = []
    /// Its add-ons for VS Code and the editors made from it.
    var addOns: [String] = []
    var parts: [Part] = []
    /// What is in the folders besides the parts.
    var rest = "Settings, sign-ins, logs and small files."
    /// It keeps its files in a container, which macOS shows only to programs with Full Disk Access.
    var usesContainer = false

    /// Every folder it keeps, besides those of its parts.
    var allFolders: [String] {
        folders + bundleIDs.flatMap { id in
            ["\(Self.support)/\(id)", "Library/Caches/\(id)", "Library/Caches/\(id).ShipIt", "Library/Logs/\(id)",
             "Library/HTTPStorages/\(id)", "Library/WebKit/\(id)", "Library/Containers/\(id)"]
        }
    }

    /// Its parts, and those that every app with add-ons has.
    var allParts: [Part] {
        guard !addOns.isEmpty else { return parts }
        return parts + [
            Part(kind: .addOns, title: "Add-ons for editors",
                 note: "What it installed in VS Code and other editors. Uninstall it in the editors where you don't use it.",
                 folders: Self.editors.flatMap { editor in addOns.map { "\(editor.addOns)/\($0)-*" } }),
            Part(kind: .chats, title: "Chats in editors",
                 note: "Chats, tasks and settings of its add-ons for VS Code and other editors.",
                 folders: Self.editors.flatMap { editor in addOns.map { "\(Self.support)/\(editor.support)/User/globalStorage/\($0)" } }),
        ]
    }

    /// VS Code and the editors made from it: where each keeps add-ons, and its folder in Application Support.
    private static let editors: [(addOns: String, support: String)] = [
        (".vscode/extensions", "Code"), (".vscode-insiders/extensions", "Code - Insiders"),
        (".vscode-oss/extensions", "VSCodium"), (".cursor/extensions", "Cursor"), (".windsurf/extensions", "Windsurf"),
        (".devin/extensions", "Devin"), (".antigravity/extensions", "Antigravity"),
        (".antigravity-ide/extensions", "Antigravity IDE"), (".kiro/extensions", "Kiro"), (".trae/extensions", "Trae"),
        (".trae-cn/extensions", "Trae CN"),
    ]

    // MARK: Lines many of them have

    private static let support = "Library/Application Support"

    private static func chats(_ folders: String..., title: String = "Chats", note: String = "Your conversations with it.") -> Part {
        Part(kind: .chats, title: title, note: note, folders: folders)
    }

    private static func workFolders(_ folders: String...) -> Part {
        Part(kind: .workFolders, title: "Working folders",
             note: "Folders its agents work in. They can hold files you want, so look inside before you delete anything.",
             folders: folders)
    }

    private static func worktrees(_ folders: String...) -> Part {
        Part(kind: .worktrees, title: "Worktrees",
             note: "Copies of your projects its agents work in. Before you delete one, check it for work you haven't committed.",
             folders: folders)
    }

    private static func extensions(_ folders: String..., of name: String) -> Part {
        Part(kind: .addOns, title: "Extensions", note: "Remove the ones you don't use in \(name).", folders: folders)
    }

    private static func programs(_ folders: String..., title: String = "Its own programs",
                                 note: String = "Programs it downloaded to do its work, and needs.") -> Part {
        Part(kind: .programs, title: title, note: note, folders: folders)
    }

    /// Where an app built on a web browser keeps copies of pages, compiled scripts and graphics, and
    /// nothing of the user's.
    private static func webCache(_ appFolders: String..., of name: String, clear: String? = nil) -> Part {
        let caches = ["Cache", "Cache.noindex", "Code Cache", "GPUCache", "DawnGraphiteCache", "DawnWebGPUCache",
                      "GraphiteDawnCache", "CachedData", "CachedExtensionVSIXs"]
        return Part(kind: .cache, title: "Web cache",
                    note: "Copies of pages and code \(name) keeps to open faster. "
                        + (clear ?? "Quit \(name) before you delete them. It makes them again as you use it."),
                    folders: appFolders.flatMap { folder in caches.map { "\(support)/\(folder)/\($0)" } })
    }

    private static let modelsInside = "Its models, settings and chats. Remove the models you don't use in the app."
    private static let downloadsAgain = "Models it downloaded. It downloads them again when a program needs them."

    // MARK: The list

    public static let all: [KnownApp] = [
        // Assistants and coding agents.
        KnownApp(id: "claude", name: "Claude", aliases: ["claude code", "cowork", "anthropic"],
                 bundleIDs: ["com.anthropic.claudefordesktop"],
                 folders: ["\(support)/Claude", "Library/Logs/Claude", ".claude", ".claude.json*", ".cache/claude",
                           ".config/claude", ".local/state/claude", "Library/Caches/claude-cli-nodejs"],
                 homebrew: ["claude-code", "claude-code@latest"], addOns: ["anthropic.claude-code"],
                 parts: [
                     Part(kind: .virtualMachine, title: "Virtual machine",
                          note: "The small Linux computer that Cowork runs code in. To delete it, choose Help › Troubleshooting › "
                              + "Delete Cowork VM Bundle and Restart in the Claude app. Files kept only inside it are lost, and "
                              + "Claude downloads it again when it needs it.",
                          folders: ["\(support)/Claude/vm_bundles"]),
                     chats(".claude/projects", title: "Claude Code conversations",
                           note: "Claude Code deletes them once they're 30 days old, except those from the Claude app, which stay "
                               + "until you delete them. To give those a limit too, ask Claude to set "
                               + "desktopSessionCleanupPeriodDays in your settings."),
                     workFolders("\(support)/Claude/scratch-workspaces", "\(support)/Claude/local-agent-mode-sessions"),
                     Part(kind: .temporary, title: "Temporary files",
                          note: "What Claude Code made while it worked. macOS removes what hasn't been used for a few days.",
                          folders: ["\(Places.temporaryPrefix)claude-\(getuid())"]),
                     webCache("Claude", of: "Claude",
                              clear: "To clear it, choose Help › Troubleshooting › Clear Cache and Restart in the Claude app."),
                     programs("\(support)/Claude/claude-code", "\(support)/Claude/claude-code-vm",
                              "\(support)/Claude/claude-code-fixed", ".local/share/claude", title: "Claude Code itself",
                              note: "The program, in the copies that the app and the command line each keep up to date. "
                                  + "They remove old versions by themselves."),
                 ]),
        KnownApp(id: "chatgpt", name: "ChatGPT and Codex", aliases: ["codex", "openai"],
                 bundleIDs: ["com.openai.codex", "com.openai.chat"],
                 folders: [".codex", "\(support)/Codex", "\(support)/OpenAI/Codex", "Library/Caches/Codex"],
                 homebrew: ["codex"], addOns: ["openai.chatgpt"],
                 parts: [
                     chats(".codex/sessions", ".codex/archived_sessions"),
                     worktrees(".codex/worktrees"),
                     programs(".cache/codex-runtimes", note: "Python, Node and other programs Codex brings along, and needs."),
                     webCache("Codex", of: "ChatGPT"),
                     Part(kind: .cache, title: "Crash reports", note: "Reports the app saved and never sent. Nothing needs them.",
                          folders: ["\(support)/Codex/Crashpad/pending", "\(support)/com.openai.codex/web/Crashpad/pending"]),
                 ]),
        KnownApp(id: "gemini", name: "Gemini", aliases: ["gemini cli", "gemini code assist"], bundleIDs: ["com.google.GeminiMacOS"],
                 folders: [".gemini", "\(support)/com.google.GeminiMacOS.launcher"], homebrew: ["gemini-cli"],
                 addOns: ["google.geminicodeassist"], rest: "Settings, sign-ins, chats, logs and small files."),
        KnownApp(id: "antigravity", name: "Antigravity", bundleIDs: ["com.google.antigravity", "com.google.antigravity-ide"],
                 folders: [".antigravity", ".antigravity-ide", ".antigravity-ide-server", ".gemini/antigravity",
                           ".gemini/antigravity-ide", ".gemini/antigravity-cli", "\(support)/Antigravity",
                           "\(support)/Antigravity IDE", "Library/Logs/Antigravity"],
                 homebrew: ["antigravity-cli"],
                 parts: [
                     chats(".gemini/antigravity/conversations", ".gemini/antigravity-ide/conversations",
                           ".gemini/antigravity/brain", ".gemini/antigravity-ide/brain",
                           note: "Your conversations, with the plans, pictures and logs made along the way."),
                     workFolders(".gemini/antigravity/scratch", ".gemini/antigravity-ide/scratch"),
                     extensions(".antigravity/extensions", ".antigravity-ide/extensions", of: "Antigravity"),
                     webCache("Antigravity", "Antigravity IDE", of: "Antigravity"),
                     Part(kind: .browser, title: "Browser recordings",
                          note: "Videos of its browser at work. Look through them before you delete any.",
                          folders: [".gemini/antigravity/browser_recordings", ".gemini/antigravity-ide/browser_recordings"]),
                     Part(kind: .browser, title: "Its browser's profile",
                          note: "What the browser it works in remembers, such as the sites you signed in to there.",
                          folders: [".gemini/antigravity-browser-profile"]),
                     Part(kind: .backup, title: "A backup of older chats",
                          note: "Made by an update. For some people it's the only copy, so make sure your chats are in "
                              + "Antigravity before you delete it.",
                          folders: [".gemini/antigravity-backup"]),
                 ]),
        KnownApp(id: "cursor", name: "Cursor", bundleIDs: ["com.todesktop.230313mzl4w4u92"],
                 folders: [".cursor", "\(support)/Cursor", ".config/cursor-agent", "Library/Logs/CursorAgent"],
                 homebrew: ["cursor-cli"],
                 parts: [
                     chats("\(support)/Cursor/User/globalStorage", "\(support)/Cursor/User/workspaceStorage",
                           note: "Where Cursor keeps your chats. It can shrink this without losing any: with no agents running, "
                               + "press ⇧⌘P in Cursor and run GC Agent KV Blobs."),
                     Part(kind: .backup, title: "Old database backup",
                          note: "An old copy of Cursor's database that it no longer updates. Your current chats aren't in it.",
                          folders: ["\(support)/Cursor/User/globalStorage/state.vscdb.backup"]),
                     worktrees(".cursor/worktrees"),
                     extensions(".cursor/extensions", of: "Cursor"),
                     webCache("Cursor", of: "Cursor"),
                     programs(".local/share/cursor-agent", title: "Cursor's command line", note: "The cursor-agent program."),
                 ]),
        KnownApp(id: "windsurf", name: "Windsurf", aliases: ["devin", "codeium"], bundleIDs: ["com.exafunction.windsurf"],
                 folders: [".windsurf", ".devin", ".codeium/windsurf", "\(support)/Windsurf", "\(support)/Devin"],
                 homebrew: ["devin-cli"],
                 parts: [extensions(".windsurf/extensions", ".devin/extensions", of: "Windsurf"),
                         webCache("Windsurf", "Devin", of: "Windsurf")]),
        KnownApp(id: "trae", name: "Trae", bundleIDs: ["com.trae.app", "cn.trae.app"],
                 folders: [".trae", ".trae-cn", "\(support)/Trae", "\(support)/Trae CN"],
                 parts: [extensions(".trae/extensions", ".trae-cn/extensions", of: "Trae")]),
        KnownApp(id: "kiro", name: "Kiro", bundleIDs: ["dev.kiro.desktop"],
                 folders: [".kiro", "\(support)/Kiro", "\(support)/kiro-cli", "Library/Caches/dev.kiro.cli"],
                 homebrew: ["kiro-cli"], parts: [extensions(".kiro/extensions", of: "Kiro")]),
        KnownApp(id: "opencode", name: "OpenCode", bundleIDs: ["ai.opencode.desktop"],
                 folders: [".opencode", ".local/share/opencode", ".local/state/opencode", ".cache/opencode", ".config/opencode",
                           "\(support)/co.anomaly.opencode", "\(support)/rune-opencode.stable",
                           "Library/Caches/co.anomaly.opencode", "Library/Caches/rune-opencode.stable"],
                 homebrew: ["opencode"], addOns: ["sst-dev.opencode"],
                 parts: [
                     worktrees(".local/share/opencode/worktree"),
                     programs(".opencode/bin", "\(support)/ai.opencode.desktop/cli", "\(support)/rune-opencode.stable/cli",
                              title: "OpenCode itself", note: "The program, in the copies that the app and the command line each keep."),
                     programs("\(support)/co.anomaly.opencode/browser-engine", title: "Its own browser",
                              note: "The browser it works in, which it needs."),
                     webCache("ai.opencode.desktop", of: "OpenCode"),
                 ],
                 rest: "Settings, sign-ins, chats, logs and small files."),
        KnownApp(id: "copilot", name: "GitHub Copilot", bundleIDs: ["com.github.githubapp"],
                 folders: [".copilot", ".github-copilot-cli", "Library/Caches/copilot", "Library/Caches/github-copilot-sdk",
                           "Library/Caches/copilot-desktop-gh-*", "Library/Caches/github-copilot-git-*"],
                 homebrew: ["copilot-cli"], addOns: ["github.copilot", "github.copilot-chat"]),
        KnownApp(id: "cline", name: "Cline", folders: [".cline"], homebrew: ["cline"], addOns: ["saoudrizwan.claude-dev"]),
        KnownApp(id: "roo", name: "Roo Code", folders: [".roo"], addOns: ["rooveterinaryinc.roo-cline"]),
        KnownApp(id: "kilo", name: "Kilo Code", folders: [".kilo", ".kilocode"], addOns: ["kilocode.kilo-code"]),
        KnownApp(id: "continue", name: "Continue", folders: [".continue"], addOns: ["continue.continue"]),
        KnownApp(id: "goose", name: "Goose", bundleIDs: ["com.electron.goose"],
                 folders: ["\(support)/Goose", ".config/goose", ".local/share/goose", ".local/state/goose"],
                 homebrew: ["block-goose-cli"]),
        KnownApp(id: "factory", name: "Factory", aliases: ["droid"], bundleIDs: ["ai.factory.desktop", "com.electron.factory"],
                 folders: [".factory", "\(support)/Factory", "Library/Logs/Factory"]),
        KnownApp(id: "conductor", name: "Conductor", bundleIDs: ["com.conductor.app"],
                 folders: [".conductor", "\(support)/com.conductor.app*"],
                 parts: [Part(kind: .worktrees, title: "Projects and worktrees",
                              note: "Your projects, and the copies of them its agents work in. Before you delete one, check it for "
                                  + "work you haven't committed.",
                              folders: ["conductor"])]),
        KnownApp(id: "grok", name: "Grok Build", folders: [".grok"]),
        KnownApp(id: "aider", name: "Aider", folders: [".aider"], homebrew: ["aider"]),
        KnownApp(id: "crush", name: "Crush", folders: [".local/share/crush", ".config/crush"]),
        KnownApp(id: "qwen", name: "Qwen Code", folders: [".qwen"], homebrew: ["qwen-code"]),
        KnownApp(id: "kimi", name: "Kimi Code", folders: [".kimi", ".kimi-code"], homebrew: ["kimi-cli"],
                 addOns: ["moonshot-ai.kimi-code"]),
        KnownApp(id: "pi", name: "Pi", folders: [".pi"], homebrew: ["pi-coding-agent"]),
        KnownApp(id: "vibe", name: "Mistral Vibe", folders: [".vibe"], homebrew: ["mistral-vibe"]),
        KnownApp(id: "hermes", name: "Hermes Agent", folders: [".hermes"], homebrew: ["hermes-agent"]),
        KnownApp(id: "openclaw", name: "OpenClaw", bundleIDs: ["ai.openclaw.mac"],
                 folders: [".openclaw", "\(support)/OpenClaw", "Library/Caches/openclaw"], homebrew: ["openclaw-cli"]),
        KnownApp(id: "qoder", name: "Qoder", bundleIDs: ["com.qoder.app"], folders: [".qoder", "\(support)/com.qoder.app.stable"]),
        KnownApp(id: "codebuddy", name: "CodeBuddy", bundleIDs: ["com.tencent.codebuddy"],
                 folders: [".codebuddy", "\(support)/CodeBuddy", "\(support)/CodeBuddyExtension"]),
        KnownApp(id: "void", name: "Void", bundleIDs: ["com.voideditor.Void"], folders: ["\(support)/Void"]),
        KnownApp(id: "t3code", name: "T3 Code", bundleIDs: ["com.t3tools.t3code"],
                 folders: ["\(support)/T3 Code (Alpha)", "\(support)/t3code", "\(support)/t3code-v2", "Library/Caches/t3code-updater"]),
        KnownApp(id: "nimbalyst", name: "Nimbalyst", aliases: ["crystal"], bundleIDs: ["com.nimbalyst.electron", "com.stravu.crystal"],
                 folders: ["\(support)/@nimbalyst", "\(support)/Crystal", "Library/Logs/Crystal"]),
        KnownApp(id: "perplexity", name: "Perplexity", bundleIDs: ["ai.perplexity.macv3"]),
        KnownApp(id: "cherrystudio", name: "Cherry Studio", bundleIDs: ["com.kangfenmao.CherryStudio"],
                 folders: ["\(support)/CherryStudio", "Library/Caches/cherrystudio-updater", "Library/Logs/CherryStudio"],
                 rest: "Settings, chats, files you gave it and logs."),
        KnownApp(id: "chatbox", name: "Chatbox", bundleIDs: ["xyz.chatboxapp.app"], rest: "Settings, chats and logs."),

        // Models to run on this Mac, and the apps that run them.
        KnownApp(id: "ollama", name: "Ollama", bundleIDs: ["com.electron.ollama"],
                 folders: [".ollama", "\(support)/Ollama", "Library/Caches/ollama"], homebrew: ["ollama"],
                 parts: [Part(kind: .models, title: "Other model files",
                              note: "Small models, and downloads that stopped halfway, which Ollama clears by itself.",
                              folders: [".ollama/models"])]),
        KnownApp(id: "lmstudio", name: "LM Studio", bundleIDs: ["ai.elementlabs.lmstudio"],
                 folders: [".lmstudio", ".cache/lm-studio", "\(support)/LM Studio", "Library/Logs/LM Studio"],
                 parts: [
                     chats(".lmstudio/conversations", ".cache/lm-studio/conversations"),
                     programs(".lmstudio/extensions", ".cache/lm-studio/extensions", title: "Engines and plugins",
                              note: "What runs the models. Remove the ones you don't use in LM Studio."),
                 ]),
        KnownApp(id: "huggingface", name: "Hugging Face", aliases: ["hf", "transformers"], folders: [".cache/huggingface"],
                 homebrew: ["hf"],
                 parts: [Part(kind: .models, title: "Smaller models",
                              note: "Models and datasets too small for a line each. They download again when a program needs them.",
                              folders: [".cache/huggingface/hub"])]),
        KnownApp(id: "llamacpp", name: "llama.cpp", folders: ["Library/Caches/llama.cpp"], homebrew: ["llama.cpp"],
                 rest: downloadsAgain),
        KnownApp(id: "dockermodels", name: "Docker Model Runner", folders: [".docker/models"],
                 rest: "Models it downloaded. docker model ls lists them, and docker model rm removes one."),
        KnownApp(id: "jan", name: "Jan", bundleIDs: ["jan.ai.app"], folders: ["\(support)/Jan"], rest: modelsInside),
        KnownApp(id: "gpt4all", name: "GPT4All", folders: ["\(support)/nomic.ai/GPT4All", "\(support)/GPT4All"], rest: modelsInside),
        KnownApp(id: "msty", name: "Msty", bundleIDs: ["app.msty.app"], folders: ["\(support)/Msty", "Library/Logs/Msty"],
                 rest: modelsInside),
        KnownApp(id: "anythingllm", name: "AnythingLLM", folders: ["\(support)/anythingllm-desktop"], rest: modelsInside),
        KnownApp(id: "openwebui", name: "Open WebUI", bundleIDs: ["com.openwebui.desktop"], folders: ["\(support)/open-webui"],
                 rest: modelsInside),
        KnownApp(id: "osaurus", name: "Osaurus", bundleIDs: ["com.dinoki.osaurus"],
                 folders: ["\(support)/Osaurus", "Library/Logs/Osaurus", "MLXModels"], rest: modelsInside),

        // Pictures and speech.
        KnownApp(id: "diffusionbee", name: "DiffusionBee", folders: [".diffusionbee", "\(support)/DiffusionBee"],
                 rest: "Its models, settings and pictures. Remove the models you don't use in the app."),
        KnownApp(id: "drawthings", name: "Draw Things", bundleIDs: ["com.liuliu.draw-things"],
                 rest: "Its models, settings and pictures. Remove the models you don't use in the app.", usesContainer: true),
        KnownApp(id: "mochidiffusion", name: "Mochi Diffusion", bundleIDs: ["com.joshua-park.Mochi-Diffusion"],
                 folders: ["\(support)/MochiDiffusion", "MochiDiffusion"], rest: "Its models, settings and pictures."),
        KnownApp(id: "upscayl", name: "Upscayl", bundleIDs: ["org.upscayl.app"], folders: ["\(support)/Upscayl"]),
        KnownApp(id: "macwhisper", name: "MacWhisper", bundleIDs: ["com.goodsnooze.MacWhisper"],
                 folders: ["\(support)/MacWhisper"],
                 rest: "Its models, settings and transcripts. Remove the models you don't use in the app.", usesContainer: true),
        KnownApp(id: "superwhisper", name: "superwhisper", bundleIDs: ["com.superduper.superwhisper"],
                 folders: ["\(support)/superwhisper"], rest: "Its models and settings. Remove the models you don't use in the app."),
        KnownApp(id: "wisprflow", name: "Wispr Flow", bundleIDs: ["com.electron.wispr-flow"],
                 folders: ["\(support)/Wispr Flow", "Library/Logs/Wispr Flow"]),
        KnownApp(id: "voiceink", name: "VoiceInk", bundleIDs: ["com.prakashjoshipax.VoiceInk"], folders: ["\(support)/VoiceInk"],
                 rest: "Its models, settings and recordings. Remove the models you don't use in the app."),
        KnownApp(id: "handy", name: "Handy", bundleIDs: ["com.pais.handy"],
                 rest: "Its models, settings and recordings. Remove the models you don't use in the app."),
        KnownApp(id: "aquavoice", name: "Aqua Voice", bundleIDs: ["com.electron.aqua-voice"],
                 folders: ["\(support)/Aqua Voice", "Library/Logs/Aqua Voice"]),
        KnownApp(id: "willow", name: "Willow Voice", bundleIDs: ["com.seewillow.WillowMac"]),

        // What programs written in Python download, usually without a word.
        KnownApp(id: "whisper", name: "Whisper", folders: [".cache/whisper"], homebrew: ["openai-whisper"], rest: downloadsAgain),
        KnownApp(id: "pytorch", name: "PyTorch", aliases: ["torch"], folders: [".cache/torch"],
                 rest: "Models and code that PyTorch downloaded. It downloads them again when a program needs them."),
        KnownApp(id: "keras", name: "Keras", folders: [".keras"],
                 rest: "Models and datasets it downloaded. It downloads them again when a program needs them."),
        KnownApp(id: "modelscope", name: "ModelScope", folders: [".cache/modelscope"], rest: downloadsAgain),
        KnownApp(id: "kaggle", name: "Kaggle", folders: [".cache/kagglehub"],
                 rest: "Models and datasets it downloaded. It downloads them again when a program needs them."),
        KnownApp(id: "llamaindex", name: "LlamaIndex", folders: ["Library/Caches/llama_index"], rest: downloadsAgain),
        KnownApp(id: "chroma", name: "Chroma", folders: [".cache/chroma"], rest: downloadsAgain),
        KnownApp(id: "rembg", name: "rembg", folders: [".rembg", ".u2net"], rest: downloadsAgain),
        KnownApp(id: "easyocr", name: "EasyOCR", folders: [".EasyOCR"], rest: downloadsAgain),
        KnownApp(id: "insightface", name: "InsightFace", folders: [".insightface"], rest: downloadsAgain),
        KnownApp(id: "docling", name: "Docling", folders: [".cache/docling"], rest: downloadsAgain),
        KnownApp(id: "paddle", name: "PaddlePaddle", aliases: ["paddleocr", "paddlex"], folders: [".paddlex", ".paddleocr"],
                 rest: downloadsAgain),

        // Chrome itself isn't counted, only the models it downloads to run on this Mac.
        KnownApp(id: "chrome", name: "Chrome's AI models",
                 folders: ["\(support)/Google/Chrome/OptGuideOnDeviceModel",
                           "\(support)/Google/Chrome/optimization_guide_model_store"],
                 rest: "Models Chrome runs on this Mac. It downloads and replaces them by itself."),
    ]

    /// The apps a word may mean, as typed on the command line: "codex", "lm studio" or just "anti".
    public static func matching(_ word: String) -> [Name] {
        let word = simplified(word)
        guard !word.isEmpty else { return [] }
        let exact = names.filter { $0.words.contains(word) }
        return (exact.isEmpty ? names.filter { $0.words.contains { $0.hasPrefix(word) } } : exact).map(\.name)
    }

    public struct Name: Equatable, Sendable {
        public let id: String
        public let name: String
    }

    /// Every app's name, with the words that mean it.
    private static let names: [(name: Name, words: [String])] =
        all.map { (Name(id: $0.id, name: $0.name), ([$0.id, $0.name] + $0.aliases).map(simplified)) }
        + [(Name(id: AppleIntelligence.id, name: AppleIntelligence.name), ["appleintelligence", "apple", "macos"])]

    private static func simplified(_ text: String) -> String {
        String(text.lowercased().filter { $0.isLetter || $0.isNumber })
    }
}
