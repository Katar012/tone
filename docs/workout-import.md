# XERCES workbook import

```sh
python3 -m venv .venv
.venv/bin/pip install -r tools/requirements.txt
.venv/bin/python tools/import_training_program.py /private/XERCES_52_Week_Training_Program.xlsx
.venv/bin/python tools/validate_training_program.py /private/XERCES_52_Week_Training_Program.xlsx
```

The converter reads Calendar for activities, Training Log for date-specific lifting, Routines for reusable definitions, Exercise Guide for technique, and selected Progression, Safety + Fuel and Sources rows for guidance. It validates weekly set totals against Volume. It exports neither Start/Measurements nor Training Log performance columns; `DATA.txt` and `EQUIPMENT.txt` stay outside the repository.

`training-plan.v1.json` uses stable slug IDs, explicit range units and scope, load conventions, and original display values for audit. Training Log already applies deloads; the app does not reduce those sets again. Spanish program text is keyed independently in `training-plan.es.json`.

New app installations start with no program. Use **⋯ → Settings → Import 52-week training plan** to load the bundled sanitized plan. Alternatively, build routines by adding exercises to dates or restore a TONE JSON backup. Backups preserve authored routines and date labels alongside session logs. A merge rejects different custom prescriptions on the same date rather than mixing incompatible set histories.

[Validation report](xerces-import-report.json): 52 weeks, 364 days, 204 strength days, **1,716** prescriptions (one above the approximate estimate), and 31 exercises. The program runs December 14, 2026 to December 12, 2027. Deloads are weeks 12, 20, 28, 36, 44 and 52.
