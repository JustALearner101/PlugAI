# Changelog

All notable changes to **PlugAI** are documented in this file.

## [1.1.0] - 2026-12-24

### Added
- **Web Search Grounding & Citations:** Toggle **Web** directly in the composer using **DuckDuckGo (Zero-Key)**, **Tavily (BYOK)**, or **Brave Search (BYOK)** with clickable monochrome source pills above replies.
- **Cross-Model Memory:** Local SQLite `Memories` manager accessible from the drawer, automatic `<user_memory>` system prompt injection across all models, 1-tap *"Save to Memory"* on messages, and an opt-in background **Auto-Extract Memories** toggle.
- **Temporary (Incognito) Chat Mode:** Toggle in the chat top bar for zero-persistence sessions (never saved to SQLite, memory paused).
- **On-Device PDF Reader:** Pure-Dart PDF text extraction running off the UI thread (`Isolate.run`) with page markers and context budget truncation.
- **Voice Input (STT) & Read Aloud (TTS):** Native speech dictation button in the composer and Markdown-cleaned Read Aloud toggle on assistant messages.
- **Database Migration (`v1 → v2`):** Seamless Drift `onUpgrade` migration preserving all existing providers, models, personas, and chats; JSON Backup updated to include `memories` and `citationsJson`.

## [1.0.1] - 2026-12-24

### Added
- **PlugAI Custom UI Pack (`lib/core/ui/`):** Replaced 100% of stock Material widgets (`AlertDialog`, `ChoiceChip`, `SwitchListTile`, `DropdownButtonFormField`, `PopupMenuButton`, `ExpansionTile`, `SnackBar`) with custom ChatGPT × Claude × Gemini primitives and documented them in `UI_DESIGN_SYSTEM.md`.
- **Streaming Markdown Auto-Close:** Added `StreamingMarkdownSanitizer` to close incomplete fenced code blocks, bold spans, inline code, and display math mid-stream for flicker-free rendering.
- **SumoPod AI Preset & `/v1` Auto-Fallback:** Added SumoPod AI to 1-tap presets and automatic `/v1` fallback on HTTP 404 in `OpenAiCompatAdapter`.

## [1.0.0] - 2026-12-24

### Added
- Initial MVP release of **PlugAI** (100% Client-Only BYOK Flutter AI client):
  - Multi-Adapter Engine (`OpenAiCompatAdapter`, `AnthropicAdapter`, `GeminiAdapter`) with auto-fetch `/models` and manual Model ID entry.
  - Real-time 40ms throttled SSE streaming, GFM Markdown, syntax highlighting, LaTeX math, collapsible Reasoning/Thinking block, and Artifacts Live Preview (HTML, SVG, Mermaid in CSP-sandboxed WebView).
  - Tree-based Chat Branching (`< 1/N >`), Edit & Branch, Regenerate with another model, Vision image compression (Isolate), text/code attachments, Persona Studio, Token & Cost Dashboard (USD/IDR), SQLite FTS5 Search, and JSON/Markdown Export & Import.
