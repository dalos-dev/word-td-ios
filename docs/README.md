# Documents

| File | What it is | Kept current? |
|---|---|---|
| `ARCHITECTURE.md` | How the code is organised, the frame and night loops, the save format, and a glossary of names. | Yes |
| `HANDOFF.md` | Where the project stands and what a newcomer needs first. | As of its date |
| `NOTES.md` | Working notes: confirmed facts, traps, corrections made at review. Read before changing code. | Appended to |
| `PERF_AUDIT.md` | Performance audit: benchmark cases, baseline, proved bounds, findings; section 9 has the latest measured state. | Record, with a dated final section |
| `QUALITY_AUDIT.md` | Code-quality audit: metric definitions, baseline, findings, identity-check coverage; the last section has the latest state. | Record, with a dated final section |
| `UI_REVIEW.md` | The interface layout system and a screen-by-screen critique with what was changed. | Record |
| `process/PACKAGE_BRIEF.md`, `process/REVIEW_BRIEF.md` | The rules given to the threads that made and reviewed the performance and quality changes. | Record |

The audits are records of work done in December 2026. Paths in them are as they were then: `Linux/equiv_*.swift` are now
under `Linux/equiv/`, `Linux/preview.py` is `tools/preview.py`, `Linux/equiv_strand.swift` is `Linux/equiv/equiv_archipelago.swift`, and identifiers were renamed: stone -> landmark, gap -> erasure,
relic -> curio, strand -> archipelago, Signature -> Power (so `Core/Strand.swift` is `Core/Archipelago.swift`, `Core/Signature.swift`
is `Core/Powers.swift`, `Core/StoneArt.swift` is `Core/LandmarkArt.swift`).
