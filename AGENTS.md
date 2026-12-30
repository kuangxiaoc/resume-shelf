# Repository instructions

This repository is the source of the macOS-native `Resume Shelf`（简历架）workspace.
The active implementation is the Swift package in `Sources/`; the root
`SKILL.md`, `scripts/resume.mjs`, `contracts/`, and `templates/` are retained as
legacy material and must not become a second runtime source of truth.

## Product boundaries

- The app and CLI share `ResumeCore`; the GUI must not maintain separate
  persistence or validation logic.
- SQLite is the only runtime source of truth for materials. Templates and
  attachments live on the filesystem.
- External dependencies are limited to system `xelatex` and an external agent.
  Do not add model SDKs, network services, Electron/WebView shells, daemons,
  telemetry, or background services.
- Each resume on the GUI bookshelf is read-only. The external agent writes
  `.tex`, while the tool stores named resumes in the app, compiles them, and
  enforces one A4 page.
- Do not add source-reference manifests, revision tracking, draft history,
  archives, undo, automatic backups, or automatic regeneration.
- Do not add real personal information or generated PDFs to the repository.

## Development rules

- Keep `Sources/ResumeCore` free of AppKit/SwiftUI UI concerns.
- CLI success output on `stdout` must remain valid JSON; failures go to
  `stderr` with a non-zero exit.
- Do not modify `templates/resume.cls` unless explicitly requested. The built-in
  copy lives under `Sources/ResumeCore/Resources/templates/default/`.
- When the workflow or interface changes, update `README.md`,
  `docs/requirements_working_brief.md`, and `docs/baseline_sample.md` together.
