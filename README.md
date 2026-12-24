# PlugAI

**One clean, local-first mobile AI client for every model.**  
Bring Your Own Key (BYOK) — plug in **OpenRouter, SumoPod AI, OpenAI, Anthropic, Google Gemini, DeepSeek, Groq, Together, Fireworks**, or self-hosted **Ollama / LM Studio** on your local Wi-Fi, with a flagship UI inspired by ChatGPT, Claude, Grok, and Gemini.

[![Flutter](https://img.shields.io/badge/Flutter-3.50%2B-02569B?logo=flutter&logoColor=white)](https://flutter.dev)
[![License: MIT](https://img.shields.io/badge/License-MIT-171717.svg)](LICENSE)
[![Release](https://img.shields.io/github/v/release/JustALearner101/PlugAI?color=D97757&label=Download%20APK)](https://github.com/JustALearner101/PlugAI/releases/latest)

---

## Why PlugAI?

* **100% Client-Only & Privacy-First:** Zero middleman servers, zero telemetry, zero accounts. Your API keys are encrypted on-device in **Android Keystore / iOS Keychain**, and requests go directly from your phone to your chosen provider.
* **Works with Cloud & Local LAN LLMs:** HTTPS is strictly enforced for public endpoints while RFC1918 local addresses (`192.168.x.x`, `localhost`, `.local`) work seamlessly for **Ollama** and **LM Studio**.
* **Unified Custom UI Pack:** Every screen, bottom sheet, segmented control, toggle, and floating toast is built with the custom **PlugAI UI Pack** ([`UI_DESIGN_SYSTEM.md`](UI_DESIGN_SYSTEM.md)) — Light, Dark Graphite, and True AMOLED Black themes.

---

## Key Features (v1.1.0)

### Multi-Provider & Model Engine
* **3 Native Adapters:** OpenAI-Compatible (with automatic `/v1` fallback), **Anthropic Native** (`/v1/messages` + Extended Thinking), and **Google Gemini Native** (`x-goog-api-key` + `thinkingConfig`).
* **12 Built-in 1-Tap Presets:** OpenRouter, SumoPod AI, OpenAI, Anthropic, Google Gemini, DeepSeek, Groq, Together AI, Fireworks AI, Ollama (Local), LM Studio (Local), and Custom.
* **Auto-Discovery + Manual Override:** Fetch `/models` automatically (including OpenRouter per-1M token pricing & modality flags) or add any custom Model ID manually.

### Flagship Chat Experience
* **60/120fps Throttled Streaming:** Isolated bubble rebuilds at 40ms intervals + `StreamingMarkdownSanitizer` (auto-closes incomplete code fences, bold, and LaTeX mid-stream for zero flicker).
* **Rich Rendering:** GitHub Flavored Markdown, horizontally scrollable tables, syntax-highlighted code blocks with 1-tap Copy, and inline/display **LaTeX math**.
* **Reasoning / Thinking Accordion:** Native support for DeepSeek-R1, QwQ, Claude Extended Thinking, OpenAI o-series, Gemini Thinking, and `<think>...</think>` tags with elapsed duration.
* **Tree-Based Chat Branching (`< 1/N >`):** Edit any past message or regenerate with a different model to create parallel branches without losing earlier replies.
* **Artifacts Live Preview:** Auto-detects **HTML/CSS/JS**, **SVG**, and **Mermaid** diagrams and renders them in a CSP-sandboxed WebView with Preview/Code toggle and file export.

### Multimodal, Grounding, Memory & Voice
* **Web Search + Citations:** Toggle **Web** in the composer for live search grounding via **DuckDuckGo (Zero-Key)**, **Tavily (BYOK)**, or **Brave Search (BYOK)** with clickable source pills.
* **Cross-Model Memory + Temporary Chat:** Save facts & preferences locally that follow you across every model, or toggle **Temporary Chat** (zero SQLite persistence, memory paused).
* **Vision, PDF & Code Attachments:** Attach photos (resized/compressed in a Dart Isolate), multi-page **PDF documents** (extracted locally off the UI thread), and text/code files.
* **Voice Input (STT) & Read Aloud (TTS):** Dictate prompts via native speech recognition and listen to replies with Markdown-cleaned speech playback.

### Productivity, Analytics & Portability
* **Custom Personas & Hybrid Advanced Settings:** Clean default UI with System Prompt, Temperature, Top-P, Penalties, Max Tokens, Reasoning Effort, and Context Sliding Window on demand.
* **Token & Cost Tracker:** Per-message telemetry (tokens, `tok/s`, TTFT, cost in USD or IDR) and a usage dashboard broken down by model and provider.
* **SQLite FTS5 Search & Portable Backups:** Instant full-text search across all chats, Markdown export for single chats, and full JSON Export/Import (**API keys are strictly excluded**).

---

## Download (Android)

Download the latest signed APK from [**GitHub Releases**](https://github.com/JustALearner101/PlugAI/releases/latest):
* **`PlugAI-v1.1.0-arm64-v8a.apk`** *(Recommended for almost all modern Android phones — 27.4 MB)*
* **`PlugAI-v1.1.0-armeabi-v7a.apk`** *(Older 32-bit ARM devices — 26.1 MB)*
* **`PlugAI-v1.1.0-x86_64.apk`** *(Emulators / x86_64 tablets — 28.8 MB)*

---

## Architecture

Feature-first **Clean Architecture + Riverpod + Drift (SQLite + FTS5)**:

```text
lib/
├── core/
│   ├── constants/        # 12 provider presets & supported file extensions
│   ├── errors/           # Typed AppFailure HTTP diagnostics
│   ├── network/          # Defensive SSE parser & <think> tag splitter
│   ├── router/           # GoRouter routes
│   ├── security/         # Hardware ApiKeyVault & HTTPS/LAN URL validator
│   ├── settings/         # Persistent AppSettings & ModelParameters
│   ├── theme/            # Light, Dark Graphite, and AMOLED design tokens
│   ├── ui/               # PlugAI Custom UI Pack (zero stock Material widgets)
│   └── utils/            # TokenEstimator, Isolate ImageProcessor & PdfExtractor
├── database/             # Drift v2 schema (Providers, Models, Personas, Conversations, Messages, Memories, UsageLogs) + FTS5
└── features/
    ├── artifacts/        # HTML / SVG / Mermaid detector & CSP-sandboxed WebView
    ├── backup/           # JSON Export/Import, Markdown export, SettingsScreen
    ├── chat/             # Tree branching, 40ms throttled streaming, Markdown/LaTeX
    ├── memory/           # Cross-model MemoryManager & optional auto-extraction
    ├── onboarding/       # <60s first-run provider setup
    ├── personas/         # Persona Studio CRUD
    ├── providers/        # Multi-Adapter Engine (OpenAI-compat, Anthropic, Gemini)
    ├── search/           # Web Search grounding (DuckDuckGo, Tavily, Brave) & CitationsStrip
    ├── usage/            # Token & spend analytics dashboard
    └── voice/            # Native STT dictation & Markdown-cleaned TTS playback
```

---

## Build from Source

### Prerequisites
* Flutter SDK `3.50+` (Dart `3.14+`)
* Android SDK (API 34–36) for Android builds, or Xcode on macOS for iOS builds

### Commands
```bash
git clone https://github.com/JustALearner101/PlugAI.git
cd PlugAI

# Install dependencies
flutter pub get

# (Optional) Regenerate Drift database code if editing tables
dart run build_runner build

# Static analysis & unit/widget tests
flutter analyze
flutter test

# Build split-per-ABI release APKs
flutter build apk --release --split-per-abi
```

---

## Documentation
* [Product Requirements Document (`PRD.md`)](PRD.md)
* [UI Design System (`UI_DESIGN_SYSTEM.md`)](UI_DESIGN_SYSTEM.md)
* [Changelog (`CHANGELOG.md`)](CHANGELOG.md)

## License

Released under the [MIT License](LICENSE).
