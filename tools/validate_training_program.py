"""Validate that committed XERCES artifacts match the authoritative workbook."""

import argparse
import json
from pathlib import Path

from openpyxl import load_workbook

from import_training_program import extract, report, require


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("workbook", type=Path)
    args = parser.parse_args()
    workbook = load_workbook(args.workbook, read_only=True, data_only=True)
    try:
        seed = extract(workbook)
    finally:
        workbook.close()
    for filename, expected in (("assets/seed/training-plan.v1.json", seed),
                               ("docs/xerces-import-report.json", report(seed))):
        require(json.loads(Path(filename).read_text(encoding="utf-8")) == expected,
                f"{filename} differs from workbook conversion")
    print(json.dumps(report(seed), indent=2))


if __name__ == "__main__":
    main()
