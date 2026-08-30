"""Run the SQL correctness benchmark.

Each case pairs a reference query with one or more variants that look reasonable and
are wrong. The benchmark's own test is that every variant actually returns something
different from its reference against the fixture. A case whose trap does not fire is
a case that proves nothing, so it is reported as BROKEN and the run exits non-zero.

    python run_benchmark.py                 # run everything, summary table
    python run_benchmark.py --case 04       # one case, by id prefix
    python run_benchmark.py --case 04 --show # ... and print both result sets
"""

from __future__ import annotations

import argparse
import sqlite3
import sys
from dataclasses import dataclass
from pathlib import Path

import yaml

ROOT = Path(__file__).parent
SCHEMA = ROOT / "schema.sql"
CASES_DIR = ROOT / "cases"

Rows = list[tuple]


@dataclass
class Variant:
    sql: str
    why_wrong: str


@dataclass
class Case:
    id: str
    title: str
    failure_class: str
    task: str
    reference: str
    variants: list[Variant]


def load_cases() -> list[Case]:
    cases: list[Case] = []
    for path in sorted(CASES_DIR.glob("*.yaml")):
        for raw in yaml.safe_load(path.read_text(encoding="utf-8")):
            cases.append(
                Case(
                    id=raw["id"],
                    title=raw["title"],
                    failure_class=raw["failure_class"],
                    task=raw["task"].strip(),
                    reference=raw["reference"],
                    variants=[
                        Variant(sql=v["sql"], why_wrong=v["why_wrong"].strip())
                        for v in raw["variants"]
                    ],
                )
            )
    return sorted(cases, key=lambda c: c.id)


def fresh_db() -> sqlite3.Connection:
    """A new in-memory database per query, so no case can affect another."""
    conn = sqlite3.connect(":memory:")
    conn.executescript(SCHEMA.read_text(encoding="utf-8"))
    return conn


def run(sql: str) -> Rows | str:
    """Execute a query against a fresh fixture. Returns rows, or an error string."""
    try:
        with fresh_db() as conn:
            return conn.execute(sql).fetchall()
    except sqlite3.Error as exc:
        return f"ERROR: {exc}"


def describe(result: Rows | str, limit: int = 12) -> str:
    if isinstance(result, str):
        return result
    if not result:
        return "(no rows)"
    body = "\n".join("    " + " | ".join(str(v) for v in row) for row in result[:limit])
    if len(result) > limit:
        body += f"\n    ... {len(result) - limit} more row(s)"
    return body


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--case", help="run only cases whose id starts with this")
    parser.add_argument("--show", action="store_true", help="print both result sets")
    args = parser.parse_args()

    cases = load_cases()
    if args.case:
        cases = [c for c in cases if c.id.startswith(args.case)]
        if not cases:
            print(f"no case matching {args.case!r}", file=sys.stderr)
            return 2

    broken = 0
    total_variants = 0

    for case in cases:
        expected = run(case.reference)
        print(f"\n{case.id}  —  {case.title}")
        print(f"  failure class : {case.failure_class}")
        print(f"  task          : {case.task}")

        if isinstance(expected, str):
            print(f"  REFERENCE {expected}")
            broken += len(case.variants)
            total_variants += len(case.variants)
            continue

        for n, variant in enumerate(case.variants, start=1):
            total_variants += 1
            actual = run(variant.sql)
            fired = isinstance(actual, str) or actual != expected
            label = "trap fires" if fired else "BROKEN — variant matches reference"
            if not fired:
                broken += 1
            print(f"  variant {n}     : {label}")

            if args.show:
                print("\n  expected:")
                print(describe(expected))
                print("\n  variant returned:")
                print(describe(actual))
                print("\n  why it is wrong:")
                for line in variant.why_wrong.splitlines():
                    print(f"    {line}" if line else "")
                print()

    print(
        f"\n{len(cases)} case(s), {total_variants} variant(s), "
        f"{total_variants - broken} trap(s) fired, {broken} broken."
    )
    return 1 if broken else 0


if __name__ == "__main__":
    raise SystemExit(main())
