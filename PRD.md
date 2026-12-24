# Product Requirements Document (PRD) — PlugAI *(Working Title)*

| Field | Detail |
| :--- | :--- |
| **Product Name** | **PlugAI** *(placeholder — dapat diganti sebelum rilis)* |
| **Document Version** | 1.0.0 |
| **Status** | Approved for Architecture & Implementation |
| **Target Platforms** | Android & iOS (Flutter) |
| **Architecture Model** | 100% Client-Only (Local-First), BYOK (Bring Your Own Key) |
| **State & Architecture** | Feature-first Clean Architecture + Riverpod |
| **Distribution / License** | Gratis / Open-Source (monetisasi ditentukan kemudian) |
| **Last Updated** | 2026-12-24 |

---

## 1. Executive Summary & Vision

### 1.1 Latar Belakang & Masalah
Aplikasi AI mobile resmi seperti ChatGPT, Claude, Grok, dan Gemini menawarkan pengalaman pengguna (*UX*) yang sangat mulus, namun mengunci pengguna pada satu ekosistem model, biaya langganan bulanan tetap, serta keterbatasan kustomisasi parameter maupun penggunaan model *open-source* atau *self-hosted*.

Sebaliknya, banyak klien *third-party* BYOK (*Bring Your Own Key*) di mobile yang tampilannya kaku, terlalu teknis bagi penggunaan harian, tidak mendukung *rendering* modern (seperti *Reasoning Block* atau *Artifacts Preview*), atau mewajibkan akun/server perantara yang mengurangi privasi.

### 1.2 Solusi & Visi Produk
**PlugAI** adalah aplikasi mobile AI *chat client* **100% client-only (local-first)** berbasis Flutter yang menghadirkan pengalaman setara aplikasi resmi (ChatGPT, Claude, Grok, Gemini) namun sepenuhnya **pluggable** untuk berbagai *provider* API komersial, agregator model *open-source*, maupun model lokal (*self-hosted*).

### 1.3 Core Value Proposition
1. **Zero Middleman & Privacy-First:** API key tersimpan terenkripsi di *hardware keystore* perangkat. Semua *request* langsung dikirim dari HP ke endpoint *provider* tanpa melewati server perantara.
2. **Satu Aplikasi, Ratusan Model:** Mendukung *OpenAI-compatible API* (OpenRouter, Groq, DeepSeek, Together, Fireworks, OpenAI, Ollama, LM Studio, vLLM) sekaligus *native adapter* untuk **Anthropic** dan **Google Gemini**.
3. **Hybrid UX (Clean by Default, Power on Demand):** Tampilan utama bersih dan nyaman untuk *chat* harian, namun tetap menyediakan kontrol penuh (*System Prompt*, *Personas*, parameter inferensi, *branching*, dan *cost tracker*) tanpa harus meninggalkan aplikasi.
4. **Native-Grade Output Experience:** *Streaming* mulus 60/120fps dengan *Markdown*, *syntax highlighting*, *LaTeX*, blok *Reasoning/Thinking*, dan *Artifacts Live Preview* langsung di dalam aplikasi.

---

## 2. Target Audience & User Personas

| Persona | Karakteristik | Kebutuhan Utama |
| :--- | :--- | :--- |
| **1. Developer & Power User** | Sering memakai API OpenRouter, Anthropic, OpenAI, atau DeepSeek; butuh kontrol penuh atas model & prompt. | Ganti model di tengah *chat*, *code block* rapi, *Artifacts preview* (HTML/SVG/Mermaid), *token/cost tracking*, dan *chat branching*. |
| **2. Open-Source & Local LLM Enthusiast** | Menjalankan Ollama / LM Studio / vLLM di PC atau server rumah, atau pakai Groq/Together untuk model *open-weights*. | Konfigurasi *Custom Base URL*, *auto-fetch* `/v1/models`, akses jaringan LAN lokal tanpa hambatan cloud backend. |
| **3. Privacy-Conscious Daily User** | Ingin pengalaman *chat* sebersih ChatGPT/Claude tanpa langganan bulanan mahal dan tanpa data disimpan di server pihak ketiga. | UI default yang simpel, *Custom Personas* sekali tekan, *pay-per-use* hemat via BYOK, serta riwayat chat 100% lokal + bisa di-backup. |

---

## 3. Product Positioning & Design Principles

1. **Hybrid Progressive Disclosure:**
   - Layar *chat* default hanya menampilkan elemen esensial: *model selector*, riwayat pesan, *composer*, tombol *attach*, dan tombol *send/stop*.
   - Pengaturan teknis (`temperature`, `top_p`, `max_tokens`, *penalties*, *context window*, *system prompt* kustom) ditempatkan di *bottom sheet* **Advanced Settings** agar tidak membebani UI utama.
2. **Local-First, Always Accessible:** Seluruh riwayat percakapan, persona, dan pengaturan tersimpan di SQLite lokal (*Drift*) sehingga bisa dibuka dan dicari kapan saja secara *offline*.
3. **Performance-First Streaming:** Proses *streaming* token tidak boleh menyebabkan *frame drop* atau *scroll jump* pada perangkat kelas menengah.
4. **Provider-Agnostic Core:** Domain *chat* tidak boleh bergantung pada format JSON satu *provider* tertentu; semua komunikasi LLM dinormalisasi melalui lapisan `LlmProviderAdapter`.

---

## 4. Functional Requirements — MVP (v1.0)

### 4.1 Provider & Model Management (`FR-01`)

#### `FR-01.1` Multi-Adapter Engine
Aplikasi wajib menyediakan **3 adapter inti** di MVP:
1. **OpenAI-Compatible Adapter** (`/v1/chat/completions`, SSE streaming):
   - Preset siap pakai (*1-tap template*): **OpenRouter**, **OpenAI**, **Groq**, **DeepSeek**, **Together AI**, **Fireworks AI**, **Ollama (Local)**, **LM Studio (Local)**.
   - Opsi **Custom OpenAI-Compatible Provider** dengan input bebas `Base URL`, `API Key` (opsional untuk server lokal), dan *Custom HTTP Headers* (misal `HTTP-Referer`, `X-Title`, atau header autentikasi kustom).
2. **Anthropic Native Adapter** (`/v1/messages`, SSE streaming):
   - Mendukung header `x-api-key`, `anthropic-version`, blok `thinking` (*Extended Thinking*), *system prompt* level atas, dan input gambar base64.
3. **Google Gemini Native Adapter** (`streamGenerateContent?alt=sse`):
   - Mendukung autentikasi API key via header `x-goog-api-key`, `systemInstruction`, bagian `thought` (*Thinking models*), `inlineData` untuk gambar, serta konfigurasi *generationConfig*.

#### `FR-01.2` Model Discovery & Manual Override
- **Auto-Fetch Models:** Mengambil daftar model aktif secara otomatis dari endpoint masing-masing *provider* (`GET /v1/models` untuk OpenAI-compatible & Anthropic, `GET /v1beta/models` untuk Gemini).
- **Manual Model Entry:** Pengguna dapat menambahkan `model_id` secara manual (berguna untuk *fine-tuned models*, *alias*, atau endpoint yang tidak menyediakan `/models`).
- **Model Metadata & Capabilities:** Menyimpan atau mendeteksi kapabilitas tiap model:
  - `supportsVision` (boolean)
  - `supportsReasoning` (boolean)
  - `contextLength` (integer)
  - `inputPricePer1M` & `outputPricePer1M` (double, opsional / dapat diedit user; otomatis diisi jika tersedia dari OpenRouter API).
- **Search & Favorite Models:** Pencarian cepat dan fitur *pin/favorite* model agar muncul paling atas di *Model Switcher*.

#### `FR-01.3` Connection Testing & Diagnostics
- Tombol **"Test Connection"** saat menambah/mengedit *provider*.
- Pesan error yang informatif dan dapat ditindaklanjuti (bukan *raw stack trace*): membedakan `401 Unauthorized` (API key salah), `402/429` (saldo habis / *rate limit*), `404` (*Base URL* atau *Model ID* tidak ditemukan), dan error jaringan lokal (misal IP Ollama tidak terjangkau di Wi-Fi saat ini).

---

### 4.2 Core Chat & Real-Time Streaming (`FR-02`)

#### `FR-02.1` Streaming & Generation Control
- Menampilkan respons AI secara *real-time* (SSE) dengan indikator status (*Connecting...*, *Thinking...*, *Generating...*).
- Tombol **Stop Generation** untuk membatalkan *HTTP stream* secara instan; teks parsial yang sudah diterima tetap disimpan ke database lokal dan ditandai sebagai dihentikan oleh pengguna.
- **Smart Auto-Scroll:** Layar otomatis mengikuti teks baru selama pengguna berada di bawah; jika pengguna *scroll* ke atas untuk membaca, *auto-scroll* berhenti otomatis dan muncul tombol melayang *"Scroll to bottom"*.

#### `FR-02.2` Rich Markdown, Code & Math Rendering
- Mendukung *GitHub Flavored Markdown (GFM)*: *headings*, *bold/italic/strikethrough*, *nested lists*, *task lists*, *blockquotes*, *horizontal rules*, tautan yang dapat diklik, dan **tabel dengan horizontal scroll**.
- **Code Block:** Menampilkan label bahasa pemrograman, *syntax highlighting*, tombol **Copy Code** satu ketuk (dengan *feedback* "Copied!"), dan *horizontal scroll* tanpa merusak layout *bubble*.
- **LaTeX / Math:** Mendukung rumus *inline* (`$...$`, `\(...\)`) maupun *display block* (`$$...$$`, `\[...\]`).

#### `FR-02.3` Reasoning / Thinking Block
- Mendeteksi dan memisahkan konten penalaran (*reasoning*) dari jawaban akhir secara otomatis dari dua sumber:
  1. **Native API fields:** `reasoning` / `reasoning_content` (OpenRouter, DeepSeek, Groq), blok `thinking` (Anthropic), dan `thought: true` part (Gemini).
  2. **Tag-based fallback:** Tag `<think>...</think>` yang umum pada model *open-source* (DeepSeek-R1, QwQ, dll.).
- Ditampilkan dalam komponen **collapsible accordion** di atas jawaban utama:
  - Saat proses berlangsung: menampilkan animasi *"Thinking..."* dan dapat dibuka secara *live*.
  - Setelah selesai: otomatis *collapse* (dapat diatur di *Settings*) dengan ringkasan durasi, misal **"Thought for 8.4s"**.

#### `FR-02.4` Mid-Conversation Model Switching
- Pengguna dapat mengganti model dan/atau *provider* kapan saja di tengah percakapan yang sedang berjalan.
- Setiap *bubble* jawaban asisten menampilkan **badge kecil** nama model yang menghasilkannya (misal `claude-sonnet`, `deepseek-r1`, `llama-3.3-70b`) agar riwayat tetap jelas.

---

### 4.3 Edit, Regenerate & Chat Branching (`FR-03`)

- **Tree-Based Message Storage:** Pesan disimpan sebagai struktur pohon (*parent-child tree*), bukan sekadar daftar linier.
- **Edit User Message:** Mengedit pesan pengguna mana pun (termasuk pesan lama) akan membuat **cabang (branch) baru** dan langsung mengirim ulang ke AI tanpa menghapus percakapan cabang lama.
- **Regenerate Assistant Message:**
  - *Regenerate* langsung dengan model yang sama, **atau**
  - *Regenerate with another model* (pilih model lain dari menu) untuk membandingkan kualitas jawaban pada titik yang sama.
- **Branch Navigation:** Jika suatu node pesan memiliki >1 versi (*siblings*), tampilkan kontrol navigasi **`< 2 / 3 >`** di bawah *bubble* untuk berpindah antar cabang secara instan.
- **Message Actions:** Copy teks penuh, Copy sebagai Markdown mentah, Edit, Regenerate, Delete branch, dan tampilkan detail metadata pesan (model, token, latensi, biaya).

---

### 4.4 Artifacts & Live Preview (`FR-04`)

- **Auto-Detection:** Mendeteksi blok kode yang dapat dirender langsung oleh pengguna:
  1. **HTML / CSS / JS** (dokumen HTML mandiri atau fragmen interaktif).
  2. **SVG** (grafik vektor / ikon / ilustrasi).
  3. **Mermaid** (`mermaid` fenced code block — *flowchart*, *sequence*, *ER diagram*, dll.).
- **Artifact Card:** Selain *code block* biasa, tampilkan kartu interaktif ringkas (*"Preview HTML"*, *"Preview Mermaid Diagram"*, *"Preview SVG"*) di bawah/dalam *bubble*.
- **Preview Modal / Sheet:**
  - Dirender menggunakan `webview_flutter` terisolasi.
  - Menyediakan toggle **Preview | Code**, tombol **Reload**, **Fullscreen**, **Copy Code**, dan **Share / Export File** (`.html` / `.svg`).
  - Panel *console error* sederhana (opsional/collapsible) agar developer bisa melihat error JS jika ada.
- **WebView Sandboxing:**
  - Menonaktifkan akses *file system* lokal (`allowFileAccess: false`) dan tidak pernah mengekspose *JavaScript bridge* ke data sensitif atau API key.
  - Menerapkan *Content Security Policy (CSP)* ketat pada *wrapper* HTML dan memblokir navigasi keluar ke URL eksternal tanpa konfirmasi pengguna.

---

### 4.5 Multimodal Input (`FR-05`)

#### `FR-05.1` Image Input (Vision)
- Pengguna dapat melampirkan gambar dari **Galeri** atau **Kamera** (hingga batas wajar per pesan, misal 5 gambar).
- **Client-Side Optimization:** Gambar dikompresi dan di-*resize* otomatis (misal maks sisi terpanjang `1568px`, kualitas JPEG 85%, dapat diatur di *Settings*) di dalam **Dart Isolate** agar UI tidak *freeze* dan hemat kuota/token.
- Adapter mengonversi gambar ke format payload masing-masing *provider* (OpenAI `image_url` data URI, Anthropic `image` base64 source, Gemini `inlineData`).
- **Capability Guard:** Jika pengguna melampirkan gambar saat memilih model yang ditandai *non-vision*, tampilkan peringatan lunak (*soft warning*) dengan opsi ganti model atau tetap kirim (*force send*).

#### `FR-05.2` Text & Code File Attachments
- Mendukung lampiran file teks & kode: `.txt`, `.md`, `.json`, `.yaml`, `.yml`, `.csv`, `.xml`, `.html`, `.css`, `.js`, `.ts`, `.dart`, `.py`, `.kt`, `.java`, `.swift`, `.go`, `.rs`, `.c`, `.cpp`, `.sql`, `.sh`, `.env.example`, `.log`.
- Konten file dibaca lokal di perangkat dan disisipkan secara terstruktur ke dalam pesan pengguna dengan pembatas nama file (misal blok XML/Markdown `<file name="...">...</file>`).
- Menampilkan pratinjau *chip* file (nama + ukuran + estimasi jumlah token) sebelum dikirim, serta peringatan jika ukuran file terlalu besar (misal > 500 KB).

---

### 4.6 Custom Personas, System Prompts & Model Parameters (`FR-06`)

#### `FR-06.1` Custom Personas (Presets)
- Pengguna dapat membuat, mengedit, menduplikasi, dan menghapus **Persona**.
- Setiap Persona berisi:
  - Nama & Deskripsi singkat
  - Ikon / Emoji / Warna aksen
  - **System Prompt** khusus
  - Default Provider & Model (opsional)
  - Override parameter model (opsional)
- Menyediakan 3–4 *starter personas* bawaan yang dapat dihapus/diedit (misal: *General Assistant*, *Senior Code Reviewer*, *Concise Explainer*, *Translator*).

#### `FR-06.2` Model Parameters (Hybrid Advanced Settings)
Tersedia secara global (default), per-Persona, maupun *override* per-percakapan melalui *bottom sheet* **Chat Settings**:
- **System Prompt** (editor multi-baris dengan tombol reset ke default/persona).
- **Temperature** (`0.0` – `2.0`, slider + input angka; otomatis di-*clamp* sesuai batas *provider*, misal Anthropic maks `1.0`).
- **Top-P** (`0.0` – `1.0`).
- **Max Output Tokens** (opsional / *provider default*).
- **Frequency Penalty & Presence Penalty** (khusus *provider* yang mendukung).
- **Context Window Limit (History Sliding Window):** Opsi membatasi jumlah pesan terakhir yang dikirim ke API (misal: *All*, *Last 10*, *Last 20*, *Last 50* pesan) untuk menghemat token.
- **Reasoning Effort / Thinking Budget:** Toggle atau *preset* (`Off`, `Low`, `Medium`, `High`) untuk model yang mendukung.

---

### 4.7 Token & Cost Tracker (`FR-07`)

- **Per-Message Telemetry:** Menampilkan info ringkas (dapat di-toggle tampil/sembunyi di *Settings*):
  - Input tokens, Output tokens, Reasoning tokens (jika ada)
  - Estimasi biaya pesan (USD, dengan opsi konversi estimasi IDR berdasarkan kurs manual/tetap yang dapat diatur user)
  - Kecepatan generasi (**tokens/sec**) dan **TTFT** (*Time to First Token*)
- **Per-Conversation Summary:** Total akumulasi token dan estimasi biaya dalam satu percakapan.
- **Usage Dashboard:** Halaman ringkasan penggunaan:
  - Total token & biaya harian / mingguan / bulanan
  - Breakdown per *Provider* dan per *Model*
  - Tombol reset statistik penggunaan
- **Fallback Estimation:** Jika *provider* (misal beberapa server lokal) tidak mengembalikan objek `usage` di akhir *stream*, lakukan estimasi lokal secara transparan (ditandai dengan prefix `~`, misal `~420 tokens`).

---

### 4.8 Conversation Management, Search & Data Portability (`FR-08`)

- **Auto-Title Generation:** Percakapan baru otomatis diberi judul setelah giliran pertama:
  - Mode *Smart* (opsional): memanggil model cepat/murah pilihan user untuk merangkum judul 3–6 kata.
  - Mode *Zero-Cost* (default hemat): mengambil potongan kalimat pertama pesan pengguna.
- **Organisasi Chat:** Pin ke atas, Rename, Archive, dan Delete (dengan konfirmasi / *undo snackbar*).
- **Full-Text Search:** Pencarian cepat lintas judul dan seluruh isi pesan menggunakan **SQLite FTS5** dengan highlight kata kunci.
- **Export & Import Data:**
  - **Full Backup (JSON):** Mengekspor seluruh percakapan (termasuk struktur *branching*), *personas*, konfigurasi *provider* (URL & daftar model), dan *settings* ke file `.json`.
  - **Keamanan Backup:** **API Key dikecualikan secara default** dari file ekspor JSON agar tidak bocor jika file dibagikan/disimpan di cloud. *(Opsional: sediakan toggle eksplisit dengan peringatan keras jika user ingin menyertakan key dalam backup terenkripsi password).*
  - **Import JSON:** Memulihkan data dengan mode *Merge* (gabung tanpa menimpa ID yang sama) atau *Replace*.
  - **Export Single Chat (Markdown):** Mengekspor cabang aktif sebuah percakapan ke file `.md` yang rapi (siap disalin/dibagikan ke Notion, Obsidian, atau GitHub).

---

## 5. Non-Functional Requirements (NFRs)

### 5.1 Performance & Fluidity
- **Frame Rate:** Wajib stabil di **60fps / 120fps** saat *streaming* teks panjang.
- **Stream Throttling:** Buffer token dari SSE dan *flush* ke state UI setiap **30–50ms** untuk mencegah *re-parse* Markdown berlebihan per karakter.
- **Scoped Rebuilds:** Hanya *widget bubble* aktif paling bawah yang *rebuild* selama *streaming*; pesan historis dibungkus dalam `RepaintBoundary` dan di-render malas via `ListView.builder`.
- **Off-Main-Thread Processing:** Kompresi gambar, konversi base64, parsing JSON backup besar, dan komputasi *diff/search* berat wajib berjalan di **Dart Isolate** (`Isolate.run` / `compute`).
- **App Footprint:** Target cold start **< 1.5 detik** pada perangkat kelas menengah; ukuran release APK/AAB target **< 30 MB**.

### 5.2 Security & Privacy
- **API Key Encryption:** Semua API key **wajib** disimpan menggunakan `flutter_secure_storage` (Android Keystore / EncryptedSharedPreferences & iOS Keychain dengan `KeychainAccessibility.first_unlock`). API key **tidak boleh** disimpan di SQLite, SharedPreferences biasa, atau dicetak ke log/crash report.
- **Zero Telemetry:** Tidak ada SDK analitik pihak ketiga (Firebase Analytics, Mixpanel, dll.) yang melacak isi chat atau kebiasaan pengguna.
- **Local Network Cleartext Policy:**
  - HTTPS diwajibkan secara default untuk semua *provider* publik.
  - HTTP tidak terenkripsi (`http://`) hanya diizinkan secara terkontrol untuk alamat lokal/LAN (`localhost`, `127.0.0.1`, `10.x.x.x`, `192.168.x.x`, `172.16-31.x.x`, `.local`) guna mendukung Ollama/LM Studio, dengan konfigurasi `network_security_config.xml` (Android) dan `NSAllowsLocalNetworking` (iOS).
- **Biometric App Lock (Nice-to-have di v1.0 / v1.1):** Opsi kunci aplikasi menggunakan biometrik perangkat untuk melindungi riwayat chat lokal.

### 5.3 Reliability & Offline Behavior
- Semua riwayat chat, persona, dan pengaturan tetap dapat dibaca & dicari 100% secara *offline*.
- Penanganan putus koneksi mendadak saat *streaming*: simpan konten parsial yang sudah masuk + tampilkan tombol *"Retry"* yang jelas.
- Timeout konfigurasi yang masuk akal (*connect timeout* 15 detik, *idle stream timeout* 60–120 detik mengingat model *reasoning* bisa berpikir lama sebelum mengirim token pertama).

### 5.4 UI, Theming & Accessibility
- Mendukung **Light Mode**, **Dark Mode**, dan **AMOLED True Black Mode** (hemat baterai di layar OLED).
- Desain adaptif (Material 3 di Android, nuansa bersih dan gestur natural di iOS).
- Mendukung *Dynamic Font Scaling* sistem, kontras warna minimal WCAG AA, serta *haptic feedback* halus (dapat dimatikan) saat mulai/selesai generasi atau menyalin kode.

---

## 6. Technical Architecture (Flutter)

### 6.1 Architectural Pattern: Feature-First Clean Architecture + Riverpod

```mermaid
flowchart TD
    UI["Presentation Layer (Flutter Widgets + Riverpod Notifiers)"]
    DOM["Domain Layer (Entities, Use Cases, Abstract Contracts)"]
    DATA["Data Layer (Repositories, Adapters, Drift DAOs, Secure Storage)"]
    EXT_API["External LLM APIs (OpenAI-compat, Anthropic, Gemini, Local Ollama)"]
    LOCAL_DB["Local Persistence (Drift SQLite + FTS5 + Secure Storage)"]

    UI --> DOM
    UI --> DATA
    DATA --> DOM
    DATA --> EXT_API
    DATA --> LOCAL_DB
```

### 6.2 Proposed Folder Structure

```text
lib/
├── main.dart
├── app.dart
├── core/
│   ├── constants/          # Default presets, supported extensions, limits
│   ├── errors/             # Typed Failure & Exception classes (Auth, RateLimit, Network)
│   ├── network/            # Dio / HttpClient setup, SSE line-stream parser
│   ├── router/             # GoRouter configuration
│   ├── security/           # SecureStorageService (API Key vault)
│   ├── theme/              # Light, Dark, AMOLED themes & typography
│   └── utils/              # Token estimator, image isolator, cost calculator
├── database/
│   ├── app_database.dart   # Drift database definition + FTS5 triggers
│   ├── tables/             # Drift table schemas
│   └── daos/               # ConversationsDao, MessagesDao, ProvidersDao, UsageDao
└── features/
    ├── providers/          # Provider setup, model discovery, Multi-Adapter Engine
    │   ├── domain/         # LlmProviderAdapter, LlmRequest, StreamChunk (sealed)
    │   ├── data/
    │   │   └── adapters/   # OpenAiCompatAdapter, AnthropicAdapter, GeminiAdapter
    │   └── presentation/   # Provider list, Add/Edit Provider, Model Picker
    ├── chat/               # Main chat canvas, streaming controller, branching
    │   ├── domain/         # ChatTreeHelper, SendMessageUseCase, RegenerateUseCase
    │   ├── data/           # ChatRepositoryImpl
    │   └── presentation/   # ChatScreen, MessageBubble, ReasoningBlock, Composer
    ├── artifacts/          # Artifact detector & sandboxed WebView previewer
    ├── personas/           # Persona CRUD & System Prompt preset manager
    ├── usage/              # Token & cost analytics dashboard
    └── backup/             # JSON export/import & Markdown exporter
```

### 6.3 Unified Provider Adapter Contract

Seluruh *provider* wajib mengimplementasikan kontrak tunggal agar UI dan `ChatController` sepenuhnya *provider-agnostic*:

```dart
abstract interface class LlmProviderAdapter {
  /// Mengambil daftar model yang tersedia dari endpoint provider
  Future<List<ModelInfo>> fetchModels(ProviderConfig config);

  /// Menguji validitas konektivitas & API Key
  Future<ConnectionTestResult> testConnection(ProviderConfig config);

  /// Mengirim percakapan dan mengembalikan stream event terstandarisasi
  Stream<LlmStreamEvent> streamChat(
    ProviderConfig config,
    LlmChatRequest request, {
    required CancelToken cancelToken,
  });
}

sealed class LlmStreamEvent {
  const LlmStreamEvent();
}

final class ReasoningDeltaEvent extends LlmStreamEvent {
  final String text;
  const ReasoningDeltaEvent(this.text);
}

final class ContentDeltaEvent extends LlmStreamEvent {
  final String text;
  const ContentDeltaEvent(this.text);
}

final class UsageEvent extends LlmStreamEvent {
  final int promptTokens;
  final int completionTokens;
  final int? reasoningTokens;
  const UsageEvent({
    required this.promptTokens,
    required this.completionTokens,
    this.reasoningTokens,
  });
}

final class CompletedEvent extends LlmStreamEvent {
  final String? finishReason;
  const CompletedEvent({this.finishReason});
}

final class ErrorEvent extends LlmStreamEvent {
  final AppFailure failure;
  const ErrorEvent(this.failure);
}
```

### 6.4 Database Schema (Drift / SQLite)

```mermaid
erDiagram
    PROVIDERS ||--o{ MODELS : provides
    PERSONAS ||--o{ CONVERSATIONS : configures
    CONVERSATIONS ||--o{ MESSAGES : contains
    MESSAGES ||--o{ MESSAGES : "parent_id (branching)"
    MESSAGES ||--o{ ATTACHMENTS : has
    CONVERSATIONS ||--o{ USAGE_LOGS : records

    PROVIDERS {
        text id PK
        text name
        text adapter_type "openai_compat | anthropic | gemini"
        text base_url
        text custom_headers_json
        text api_key_ref "Key ID in FlutterSecureStorage"
        boolean is_enabled
        int created_at
    }

    MODELS {
        text id PK
        text provider_id FK
        text model_id
        text display_name
        boolean supports_vision
        boolean supports_reasoning
        int context_length
        real input_price_per_1m
        real output_price_per_1m
        boolean is_favorite
        boolean is_manual
    }

    PERSONAS {
        text id PK
        text name
        text description
        text icon
        text system_prompt
        text default_model_ref FK
        text params_json
        int created_at
    }

    CONVERSATIONS {
        text id PK
        text title
        text persona_id FK
        text active_model_ref FK
        text system_prompt_override
        text params_override_json
        text current_leaf_message_id
        boolean is_pinned
        boolean is_archived
        int created_at
        int updated_at
    }

    MESSAGES {
        text id PK
        text conversation_id FK
        text parent_id FK "NULL for root message"
        int sibling_index "Order among siblings"
        text role "user | assistant | system"
        text content
        text reasoning_content
        int reasoning_duration_ms
        text model_id_used
        text provider_name_used
        int prompt_tokens
        int completion_tokens
        int reasoning_tokens
        real estimated_cost_usd
        int ttft_ms
        real tokens_per_second
        text status "streaming | completed | stopped | error"
        int created_at
    }

    ATTACHMENTS {
        text id PK
        text message_id FK
        text type "image | text_file"
        text file_name
        text mime_type
        text local_path "Stored in app documents dir"
        int size_bytes
    }

    USAGE_LOGS {
        text id PK
        text conversation_id FK
        text provider_id FK
        text model_id
        int prompt_tokens
        int completion_tokens
        real estimated_cost_usd
        int timestamp
    }
```

> **Catatan Branching:** Dengan menyimpan `parent_id` di `MESSAGES` dan `current_leaf_message_id` di `CONVERSATIONS` (atau `active_child_id` per node), aplikasi dapat merekonstruksi jalur percakapan aktif dari *leaf* ke *root* dalam hitungan milidetik sekaligus menampilkan jumlah *sibling* (`< 2 / 3 >`) di setiap titik percabangan.

### 6.5 Recommended Core Packages

| Kebutuhan | Rekomendasi Package | Alasan |
| :--- | :--- | :--- |
| State Management & DI | `flutter_riverpod` + `riverpod_annotation` | Reaktif, aman untuk *async streams*, modular, mudah dites. |
| Local Database | `drift` + `sqlite3_flutter_libs` | Type-safe SQLite di Dart, dukungan penuh SQL kustom & **FTS5**. |
| Secure Key Vault | `flutter_secure_storage` | Enkripsi native iOS Keychain & Android Keystore. |
| Networking & SSE | `dio` (dengan `ResponseType.stream`) | Mendukung `CancelToken` untuk Stop Generation, custom headers, timeout granular. |
| Routing | `go_router` | Deklaratif, siap untuk *deep-linking* & Share Sheet di fase berikutnya. |
| Immutable Models | `freezed` + `json_serializable` | *Sealed classes* untuk `LlmStreamEvent`, serialisasi JSON rapi untuk Export/Import. |
| Markdown & LaTeX | `gpt_markdown` atau `markdown` + `flutter_math_fork` + `flutter_highlight` | Mendukung *streaming* LaTeX, tabel, dan *syntax highlighting* fleksibel. |
| Artifacts Preview | `webview_flutter` | Rendering HTML/CSS/JS, SVG, dan Mermaid.js secara terisolasi. |
| Media & File Picker | `image_picker`, `file_picker`, `flutter_image_compress`, `share_plus` | Input gambar/file teks dan ekspor/share backup. |

---

## 7. UX / Screen Inventory & Key User Flows

### 7.1 First-Run Onboarding Flow (Target < 60 Detik ke Chat Pertama)
1. **Welcome Screen:** Penjelasan singkat 1 layar (*"100% Local & Private. Bawa API key kamu sendiri."*).
2. **Quick Provider Setup:** Pilih preset (OpenRouter, OpenAI, Anthropic, Gemini, Groq, DeepSeek, Ollama, Custom) → Tempel API Key (atau URL lokal) → Klik **Test & Fetch Models**.
3. **Pick Default Model:** Pilih 1 model favorit (dengan pencarian cepat) → Langsung masuk ke **Chat Screen** siap pakai.

### 7.2 Screen Inventory

| Layar / Komponen | Fungsi Utama |
| :--- | :--- |
| **Main Chat Screen** | Top bar (Drawer toggle, **Model Switcher pill**, tombol *New Chat*, tombol *Chat Settings*). Area chat *scrollable* dengan Markdown/Reasoning/Artifacts/Branch nav. Bottom composer (tombol `+` attach gambar/file, input teks auto-grow, tombol Send/Stop). |
| **Navigation Drawer** | Kolom *Search* (FTS5), daftar *Pinned Chats*, daftar riwayat chat dikelompokkan per waktu (*Today, Yesterday, Previous 7 Days*), pintasan **Personas**, **Usage & Cost**, dan **Settings**. |
| **Model & Persona Switcher Sheet** | *Bottom sheet* cepat dengan tab **Models** (Favorites + search lintas *provider*) dan tab **Personas** untuk memulai/mengganti profil chat. |
| **Chat Advanced Settings Sheet** | Override *System Prompt*, *Temperature*, *Top-P*, *Max Tokens*, *Context Window Limit*, dan *Reasoning Effort* untuk chat aktif. |
| **Artifact Preview Modal** | Tampilan penuh/sheet untuk merender HTML/SVG/Mermaid dengan toggle *Preview/Code*, *Reload*, *Copy*, dan *Export*. |
| **Providers & Models Manager** | Daftar *provider* aktif, tambah/edit *provider*, *Test Connection*, *Refresh Models*, tambah manual *Model ID*, dan edit metadata harga/kapabilitas model. |
| **Persona Studio** | Daftar & editor Persona (ikon, nama, *system prompt*, default model & parameter). |
| **Usage & Cost Dashboard** | Grafik/ringkasan token & estimasi biaya (USD/IDR) harian/bulanan, rincian per *provider* & *model*. |
| **Settings & Data Management** | Tema (Light/Dark/AMOLED), pengaturan *streaming/haptics*, *auto-title mode*, *Export/Import JSON*, dan *Clear Cache*. |

---

## 8. Future Scope & Product Roadmap

Fitur-fitur berikut **sengaja dikeluarkan dari MVP (v1.0)** agar rilis pertama cepat, stabil, dan fokus, namun arsitektur MVP sudah disiapkan agar mudah diintegrasikan:

### Phase v1.5 — Productivity & Richer Input
- **PDF & Document Parsing:** Ekstraksi teks dari PDF (lokal di Dart Isolate) dan dokumen Office.
- **Voice Mode (STT & TTS):** Dikte suara (*Speech-to-Text* via native OS atau Whisper API) serta *Read Aloud* (*Text-to-Speech*) untuk jawaban AI.
- **Projects / Knowledge Base:** Folder proyek yang menyatukan beberapa *chat* dengan *System Prompt* dan kumpulan dokumen referensi bersama.
- **OS Share Sheet Integration:** Bagikan teks, URL, atau gambar dari aplikasi lain (Browser, WhatsApp, Galeri) langsung ke PlugAI.

### Phase v2.0 — Agentic & Connected Workflows
- **Web Search Tooling:** Integrasi pencarian web *client-side* menggunakan BYOK API (*Tavily*, *Brave Search*, *Exa*, atau *DuckDuckGo*) dengan sitasi sumber.
- **Compare Mode (Arena):** Kirim 1 prompt secara paralel ke 2+ model sekaligus dengan tampilan *side-by-side* atau *tabbed swipe*.
- **Connectors & MCP (Model Context Protocol):** Integrasi ke layanan eksternal (Google Drive, GitHub, Notion, Calendar) dan *remote MCP servers* (memerlukan *lightweight OAuth relay/backend* opsional).
- **Multi-Device Sync:** Sinkronisasi riwayat chat & persona terenkripsi lintas perangkat (opsi via Google Drive/iCloud pribadi pengguna atau *self-hosted sync server*).

---

## 9. Risks, Technical Challenges & Mitigations

| Risiko / Tantangan | Dampak | Mitigasi |
| :--- | :--- | :--- |
| **UI Jank saat Streaming Markdown Panjang** | Pengalaman terasa patah-patah di HP kelas menengah. | Throttling stream 30–50ms, isolasi state ke *bubble* aktif saja, pisahkan blok Markdown per paragraf/section, gunakan `RepaintBoundary`. |
| **Inkonsistensi Format API "OpenAI-Compatible"** | Beberapa provider mengirim `usage` di chunk terpisah, menaruh `reasoning` di field berbeda, atau tidak mengirim `[DONE]`. | Buat *defensive SSE parser* di `OpenAiCompatAdapter` yang toleran terhadap variasi field (`reasoning`, `reasoning_content`, `<think>` tags) dan menangani penutupan stream tanpa sentinel `[DONE]`. |
| **OS Membunuh Koneksi di Background (iOS/Android)** | Generasi panjang terputus jika user pindah aplikasi. | Tangkap *lifecycle event*, simpan token parsial segera ke SQLite (periodik + saat *pause*), dan sediakan tombol *"Continue / Retry"* saat user kembali. |
| **Cleartext HTTP Diblokir untuk Ollama Lokal** | User tidak bisa konek ke `http://192.168.x.x:11434`. | Konfigurasi *Local Networking* khusus subnet privat (RFC1918) di Android & iOS tanpa membuka akses HTTP publik secara sembarangan. |
| **XSS / Eksekusi Berbahaya di Artifacts WebView** | Kode HTML/JS buatan AI mencoba mencuri data atau membuka tautan berbahaya. | WebView berjalan tanpa akses file lokal, tanpa *JS channel* sensitif, menggunakan CSP ketat, dan mencegat navigasi eksternal. |
| **Harga Model Berubah / Tidak Tersedia** | Estimasi *Cost Tracker* meleset. | Sinkronisasi otomatis harga dari API yang menyediakan (seperti OpenRouter), plus memungkinkan user mengedit tarif per 1M token secara manual per model. |

---

## 10. Implementation Milestones & Success Metrics

### 10.1 Build Milestones (MVP v1.0)
- **Milestone 1 — Foundation & Multi-Adapter Engine:** Setup proyek Flutter, Clean Architecture + Riverpod, Drift DB + FTS5, `flutter_secure_storage`, serta implementasi & unit test 3 adapter (`OpenAiCompat`, `Anthropic`, `Gemini`) termasuk *auto-fetch* `/models` dan SSE streaming.
- **Milestone 2 — Core Chat, Streaming & Branching:** Layar *chat* utama, *throttled streaming*, Markdown + Code + LaTeX, *Reasoning block*, *tree-based branching* (Edit, Regenerate, `< 1 / N >`), dan *mid-chat model switching*.
- **Milestone 3 — Multimodal, Personas & Artifacts:** Input gambar (kompresi Isolate) + lampiran file teks/kode, *Persona Studio* & *Advanced Parameters sheet*, serta *Artifacts Live Preview* (HTML/SVG/Mermaid) dalam sandboxed WebView.
- **Milestone 4 — Cost Tracker, Backup & Polish:** *Token & Cost Dashboard*, *full-text search*, *Export/Import JSON & Markdown*, *Light/Dark/AMOLED theming*, uji performa 60/120fps, serta *end-to-end testing* di Android & iOS.

### 10.2 Definition of Done & Success Metrics (MVP)
- **Onboarding Speed:** User baru dapat memasang API key hingga mengirim pesan pertama dalam **< 60 detik**.
- **Streaming Smoothness:** < 1% *janky frames* saat *streaming* respons > 1.500 kata berisi *code block* dan *LaTeX*.
- **Adapter Reliability:** 100% *passing integration tests* untuk skenario *streaming*, *stop generation*, *vision*, dan *reasoning* di ketiga adapter inti.
- **Privacy Guarantee:** 0 byte API key atau konten percakapan dikirim ke host mana pun selain endpoint *provider* yang secara eksplisit dikonfigurasi pengguna.
