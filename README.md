# Parashara Analyzer

Cross-platform Windows and Android application for decoding, validating,
analyzing, and reporting supplied astrology information.

The application is an analysis and decoding system. It must not behave as
an unrestricted AI fortune-telling chatbot.

## Purpose

Receive Kundali, JHora, PDF, image, scanned, or structured astrology
information, then:

1. Decode the supplied information
2. Validate extracted information
3. Perform deterministic astrology analysis (not implemented)
4. Provide traditional rule-linked remedies (not implemented)
5. Generate visual reports (not implemented)

Source data, extracted data, verified data, calculated data, rule-based
findings, traditional remedies, and AI explanations must remain distinct.

## Current stack

- Frontend: Flutter / Dart
- Backend: Python / FastAPI (PDF import and verification)
- Database: PostgreSQL 17 (document and review storage)
- Authentication: Supabase (not configured)
- Documentation: Obsidian second brain + this repository

## Platform targets

- Windows
- Android phones
- Android tablets
- Legacy Android devices where technically feasible

## Current milestone

M5 is complete. Choose Document library on Import Report to reopen a
report. Start the API with `--env-file .env.runtime` after local database
setup to retain reports across restarts. Without DATABASE_URL, records are
temporary. In Verification, accept or correct a page, then open Kundali fields
under Verified text. Highlight the source text, choose a field and row,
review the selection and save. Use a new row for each planet or Dasha period. See [project status](docs/PROJECT_STATUS.md) for test results.

Backend setup: see [`backend/README.md`](backend/README.md).

## Astrology calculations

**Not implemented.**

The calculation engine, ayanamsha, house system, and Nakshatra system are
not finalized. The application must not invent planetary positions, signs,
houses, Nakshatra, Pada, Vimshottari Dasha dates, or divisional chart
positions. Missing information must be marked unresolved.

JHora is a validation/reference source for later work, not a production
engine in this repository.

## Local setup (Flutter shell)

```text
flutter pub get
flutter analyze
flutter test
flutter run -d windows
```

Copy `.env.example` to `.env` for local placeholders. Do not commit `.env`,
credentials, or private Kundali reports.

## Local setup (backend)

See [`backend/README.md`](backend/README.md) for virtualenv, pytest, and
uvicorn commands. The health endpoint is `GET /api/v1/health`.

## Security

Never commit API keys, passwords, tokens, credentials, private Kundali
reports, or personal data.
