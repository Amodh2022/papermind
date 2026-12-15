# PaperMind

**Ask your PDFs and scans anything. Fully offline.**

PaperMind is a Flutter app that answers questions about your own documents (leases, insurance policies, manuals, scanned letters) with a language model that runs on the phone. Documents, questions and answers never leave the device. After a one-time model download it works in airplane mode.

![CI](https://github.com/Amodh2022/papermind/actions/workflows/ci.yml/badge.svg)
![Flutter](https://img.shields.io/badge/Flutter-3.50-02569B?logo=flutter)
![License: MIT](https://img.shields.io/badge/License-MIT-green.svg)

## The problem

The documents people most need answers from are the ones they least want to upload: a rental agreement, a medical bill, a tax notice. Cloud chat apps want the file on their servers, and most "chat with PDF" tools fall over on scanned paper.

PaperMind keeps the whole pipeline on the phone:

- **Reads anything:** text PDFs through PDFium, scanned PDFs and photos through the platform's own OCR (ML Kit on Android, Vision on iOS).
- **Finds the right passage:** EmbeddingGemma 2 turns every passage into a 768-dim vector, stored in a small binary index.
- **Answers with citations:** a small on-device LLM answers only from the retrieved passages and cites them like `[1]`, with the document and page one tap away. If the answer isn't there, it says so instead of guessing.
- **Shows its cost:** a benchmark screen measures embedding speed, search latency, model load time, time to first token and generation speed on the device in your hand.

## Screenshots

| Library | Ask | Benchmark |
|---|---|---|
| ![Library](docs/screenshots/library.png) | ![Ask](docs/screenshots/ask.png) | ![Benchmark](docs/screenshots/benchmark.png) |

_Screenshots go in `docs/screenshots/`. Capture them from a real device after first run._

## Architecture

Clean Architecture with BLoC. Each feature has `domain` (entities, interfaces, use cases: pure Dart), `data` (plugins and files) and `presentation` (blocs and widgets). Only `lib/app/dependencies.dart` knows the concrete classes.

```mermaid
flowchart LR
  subgraph Flutter UI
    LP[Library page] --> LB[LibraryBloc]
    CP[Ask page] --> CB[ChatBloc]
    BP[Benchmark page] --> BC[BenchmarkCubit]
  end

  subgraph Domain
    ID[ImportDocument]
    AQ[AskQuestion]
    TC[TextChunker]
    PB[PromptBuilder]
  end

  subgraph Data
    EX[DocumentTextExtractor<br/>pdfrx / PDFium]
    VI[FileVectorIndex<br/>float32 brute force]
    EM[EmbeddingGemma 2<br/>LiteRT-LM]
    LLM[Qwen3 0.6B or Gemma 4 E2B<br/>LiteRT-LM, GPU or CPU]
  end

  subgraph Native
    K[Kotlin: ML Kit OCR,<br/>SoC, RAM, thermal]
    S[Swift: Vision OCR,<br/>RAM, thermal]
  end

  LB --> ID --> EX
  ID --> TC
  ID --> EM
  ID --> VI
  CB --> AQ --> EM
  AQ --> VI
  AQ --> PB --> LLM
  EX -- scanned pages --> K & S
  BC -. device profile .-> K & S
```

**Import:** copy the file into app storage → read each page's text layer; pages with almost no text are rendered at ~180 dpi and sent to native OCR → split into ~900-character passages that never cross a page, with 150 characters of overlap → embed in batches of 16 → append to the index.

**Ask:** embed the question → cosine search over the normalised index → keep passages above a similarity floor, up to ~3,600 characters → numbered, page-tagged prompt → stream the answer token by token with timings.

### Platform channels

`dev.amodh.papermind/native` carries the work that belongs to the OS:

| Method | Android (Kotlin) | iOS (Swift) |
|---|---|---|
| `recognizeText(path)` | ML Kit Text Recognition, bundled Latin model, on a worker thread | `VNRecognizeTextRequest`, accurate mode, language correction |
| `deviceProfile()` | `Build`, `SOC_MODEL` (API 31+), `ActivityManager.MemoryInfo`, thermal status, power saver | `utsname`, `ProcessInfo` memory, cores, thermal state, Low Power Mode |

## Why these models

| Choice | Why |
|---|---|
| **[LiteRT-LM](https://ai.google.dev/edge/litert-lm)** through [`flutter_edge_ai`](https://github.com/DenisovAV/flutter_edge_ai) | Google's current on-device LLM runtime, the successor to MediaPipe LLM Inference. GPU delegate on Android and Metal on iOS, CPU fallback, one `.litertlm` file per model. The Flutter package is actively maintained and MIT licensed. |
| **Qwen3 0.6B** (default, 345 MB, int4) | Small enough to load on a mid-range phone in a couple of seconds and good at short extractive answers, which is what document Q&A needs. Apache 2.0, ungated. |
| **Gemma 4 E2B** (optional, 2.6 GB) | Noticeably better reasoning for phones with 6 GB of RAM or more. Switchable in settings. |
| **EmbeddingGemma 2, 270M** (165 MB) | Strong multilingual retrieval quality for its size, task-specific prompts for queries and documents, runs on the same runtime. |
| **Brute-force index** instead of a vector DB | A personal library is thousands to tens of thousands of passages. A linear scan of normalised float32 rows takes a few milliseconds (measured on the benchmark screen), has no native dependency and is trivial to test. |

All models are ungated, so no Hugging Face token is needed and none is stored.

## Quickstart

Requirements: Flutter 3.50+, an arm64 Android phone on Android 11+ or an iPhone on iOS 15+. Emulators can't run LiteRT-LM on x86.

```bash
git clone https://github.com/Amodh2022/papermind.git
cd papermind
flutter pub get
flutter run --release
```

On first launch pick a model and tap **Download and start**. Then add a PDF or tap **Scan a page**, switch to **Ask**, and ask a question.

```bash
flutter test           # unit, bloc and widget tests
flutter analyze
```

## Benchmarks

Run **Benchmark** on a device and tap the copy icon to get a Markdown row for this table.

| Device | RAM | Model | Backend | Embed ms/passage | Search ms (10k) | Load ms | First token ms | ≈ tokens/s |
|---|---|---|---|---|---|---|---|---|
| _your device_ | | | | | | | | |

"Tokens/s" counts streamed chunks per second after the first one; the runtime streams about one token per chunk, so treat it as approximate.

## Project layout

```
lib/
  app/            composition root, theme, navigation
  core/           native bridge, vector math, settings, file storage
  features/
    ai/           model catalogue, LiteRT-LM generator and embedder
    library/      import pipeline, chunker, text extraction, vector index
    qa/           retrieval + prompt + streaming answer
    benchmark/    on-device measurements and history
    setup/        first-run model download
    settings/     model and backend switching
android/…/MainActivity.kt   Kotlin side of the channel
ios/Runner/AppDelegate.swift Swift side of the channel
```

## Limits and next steps

- OCR uses the Latin-script models; other scripts need ML Kit's extra recognizers.
- Answers come from the four best passages, so questions that need a whole-document summary are out of scope for now.
- Next: hybrid keyword + vector search, highlighting the cited passage in a PDF viewer, and background import for large files.

## License

MIT. See [LICENSE](LICENSE). The model weights are downloaded at runtime and keep their own licences (Apache 2.0 for all three, per the `flutter_edge_ai` catalogue).
