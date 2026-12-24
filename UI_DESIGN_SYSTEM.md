# PlugAI UI Design System (`lib/core/ui/`)

Panduan resmi bahasa visual dan paket komponen *custom* **PlugAI** agar seluruh layar (Chat, Drawer, Providers, Personas, Usage, Settings, Onboarding, dan semua Bottom Sheets) terasa **100% seragam, tenang, dan setara aplikasi flagship** (ChatGPT × Claude × Gemini).

---

## 1. Visual DNA & Principles

1. **ChatGPT × Claude Hybrid Palette** ([`app_theme.dart`](lib/core/theme/app_theme.dart)):
   - **Light:** Canvas putih bersih (`#FFFFFF`), surface hangat lembut (`#F7F7F8`), hairline border (`#EEEEF1`).
   - **Dark (Default):** Graphite tenang (`#171717`), elevated surface (`#212121` / `#2B2B2B`), teks off-white (`#ECECEC`).
   - **AMOLED:** True Black (`#000000`) dengan permukaan `#0D0D0D` / `#171717`.
   - **Aksen:** Monokrom kontras tinggi untuk CTA utama (`accentPrimary`), ditambah aksen hangat *terracotta* (`#C96442` / `#D97757`) yang dipakai **hemat** hanya untuk status aktif, *thinking indicator*, tautan, dan *artifact preview*.
   - **Anti AI-Slop:** Dilarang memakai gradasi neon ungu/biru, *glassmorphism* berlebihan, atau *drop shadow* berat pada kartu.
2. **Soft-Rounded Modern Geometry (ChatGPT × Gemini):**
   - **Grouped Cards & Sections:** `18px` radius + `1px` hairline border (`borderSubtle`).
   - **Bottom Sheets:** `24px` top radius + drag handle `36×4px`.
   - **Inputs (`PlugTextField` / `PlugSelectField`):** `14px` radius dengan label statis di atas.
   - **Buttons, Segmented Controls, Composer, & Toasts:** Full pill (`999px` / `StadiumBorder`).
3. **One-Handed Bottom-Sheet First:**
   - Semua konfirmasi, rename, edit pesan, pemilihan opsi dropdown, dan menu kontekstual menggunakan **Bottom Sheet** (`PlugSheets`), bukan `AlertDialog` atau `PopupMenuButton` di sudut layar.
4. **Tuned System Typography:**
   - Memakai system font (*Roboto / SF Pro*) dengan *tight letter-spacing* pada judul (`-0.25` hingga `-0.5`) dan *editorial line-height* (`1.58`) pada isi respons AI agar nyaman dibaca panjang tanpa membengkakkan ukuran APK.

---

## 2. Custom UI Pack Catalog (`import 'package:plugai/core/ui/plug_ui.dart';`)

| Komponen | File | Menggantikan | Penggunaan |
| :--- | :--- | :--- | :--- |
| **`PlugAppBar`** & **`PlugCircleIconButton`** | `plug_app_bar.dart` | `AppBar`, `IconButton` | Header layar sekunder dengan tombol kembali berbentuk pill bulat dan *hairline divider*. |
| **`PlugButton`** | `plug_button.dart` | `FilledButton`, `OutlinedButton`, `TextButton` | Tombol full-pill (`primary`, `secondary`, `destructive`, `ghost`) dengan *loading indicator* bawaan. |
| **`PlugSegmentedControl<T>`** | `plug_segmented_control.dart` | `ChoiceChip`, `SegmentedButton` | *Sliding-pill segmented bar* animasi halus (Theme, Usage Range, Reasoning Effort, Context Window, Preview/Code). |
| **`PlugSection`**, **`PlugListRow`**, **`PlugToggle`**, **`PlugToggleRow`**, **`PlugCollapsibleSection`** | `plug_section.dart` | `Card`, `ListTile`, `SwitchListTile`, `Switch`, `ExpansionTile` | Grup pengaturan/daftar ber-inset divider, toggle pill compact `44×26px`, dan accordion halus. |
| **`PlugTextField`**, **`PlugSelectField<T>`**, **`PlugSlider`** | `plug_inputs.dart` | `TextField` (floating label), `DropdownButtonFormField`, `Slider` | Input berlabel di atas, pemilih opsi berbasis bottom sheet, dan slider hairline dengan badge nilai `monospace`. |
| **`showPlugSheet`**, **`showPlugActionSheet`**, **`showPlugConfirmSheet`**, **`showPlugPromptSheet`**, **`showPlugSelectSheet`** | `plug_sheets.dart` | `showModalBottomSheet`, `AlertDialog`, `PopupMenuButton` | Seluruh modal & menu kontekstual satu tangan yang konsisten di seluruh app. |
| **`PlugToast`** | `plug_toast.dart` | `ScaffoldMessenger.showSnackBar` | Notifikasi pill melayang di bagian atas (di bawah AppBar) agar tidak pernah bertabrakan dengan composer atau keyboard. |

---

## 3. Dos & Don'ts (Guardrails untuk Pengembangan Berikutnya)

- **DO** selalu impor `package:plugai/core/ui/plug_ui.dart` saat membuat layar atau form baru.
- **DO** pakai `context.colors` (`PlugAiColors`) untuk semua warna permukaan, border, dan teks — jangan hardcode `Colors.grey` atau `Colors.black` di widget fitur.
- **DON'T** gunakan `AlertDialog`, `ChoiceChip`, `SwitchListTile`, `DropdownButtonFormField`, `PopupMenuButton`, `ExpansionTile`, atau `ScaffoldMessenger.showSnackBar` secara langsung di `lib/features/`.
