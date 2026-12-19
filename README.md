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
- Backend: Python / FastAPI (M3 health API skeleton)
- Database: PostgreSQL (not configured)
- Authentication: Supabase (not configured)
- Documentation: Obsidian second brain + this repository

## Platform targets

- Windows
- Android phones
- Android tablets
- Legacy Android devices where technically feasible

## Current milestone

M3 is verified complete.

Backend verification:
- 6 backend tests passed
- `/api/v1/health` implemented
- Typed error handling implemented

Flutter verification:
- `flutter analyze` — no issues found
- `flutter test` — 7 tests passed

Completed earlier:

- **M1 — Flutter application shell** (approved)
- **M2 — Environment and repository alignment** (approved)
- **M3 - FastAPI skeleton implemented and verified.** (approved)

Next:

- **M4 — Document import and verification** (not started)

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
