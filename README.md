# SQL correctness benchmark

Twelve SQL queries that look right and are wrong, each with a reference query, a proof
that the two disagree, and an account of why.

```
python run_benchmark.py
12 case(s), 12 variant(s), 12 trap(s) fired, 0 broken.
```

---

## The problem this is about

Reviewing SQL is not like reviewing most code. A wrong query rarely crashes. It
returns a table, with plausible numbers in it, and nothing about the output says the
number is 597 when it should be 199.

That is a problem for a human reviewer and a worse one for an automated one. A query
that parses, runs, and returns rows has passed every cheap check available. What
remains — is this the number the question asked for — cannot be answered by looking at
the result alone. It requires knowing which mistakes produce plausible output.

This repository is a catalogue of those mistakes, made reproducible.

## How a case works

Each case has a task in plain English, a reference query, and one or more variants that
a competent person could write and believe. The runner executes both against the same
fixture and compares the result sets.

The benchmark's own test is that **every variant must actually disagree with its
reference**. A case whose trap does not fire proves nothing, so it is reported as
BROKEN and the run exits non-zero. The claims here are checked by execution, not
asserted in prose.

```
python run_benchmark.py --case 04 --show
```

prints both result sets side by side along with the explanation, which is the useful
way to read the repository for the first time.

## The twelve failure classes

| # | Failure class | What it looks like |
|---|---|---|
| 01 | Join fan-out | `SUM` over two one-to-many joins; 597 instead of 199 |
| 02 | Three-valued logic | `NOT IN` against a NULL-bearing subquery returns nothing at all |
| 03 | Outer join collapse | `LEFT JOIN` filtered in `WHERE`, silently becoming an inner join |
| 04 | `RANGE` vs `ROWS` | Default window frame lets tied dates see each other |
| 05 | NULLs in aggregates | `COUNT(*)` where `COUNT(col)` was meant |
| 06 | False deduplication | `SUM(DISTINCT ...)` collapsing two genuine equal payments |
| 07 | Wrong grain | Average order value computed over line items |
| 08 | Predicate stage | Row filter omitted, so `HAVING` counts cancelled orders |
| 09 | Integer division | Every share truncates to `0` |
| 10 | Half-open intervals | `BETWEEN` on timestamps loses the last day of the month |
| 11 | Non-composable statistics | Averaging a column that is already an average |
| 12 | Row multiplication | A join added to decorate rows changes the grain |

Cases 04, 06 and 11 are the ones worth reading first. They are the least likely to be
caught by inspection, because each of them is *correct on most data* — 04 needs a tie,
06 needs two equal values, 11 needs groups of differing size. All three pass a small
sample and fail in production.

## The fixture

`schema.sql` builds a deliberately tiny database: five customers, seven orders, ten
line items, seven payments. Every row is there to make one failure observable —

- order 1001 has three items and two payments, so any query joining both multiplies six ways
- order 1002 was paid in two **equal** instalments, which is what breaks `SUM(DISTINCT)`
- `blocked_customers` contains a NULL, which is the whole of case 02
- orders 1002 and 1003 share a date, so `RANGE` frames collapse them
- order 1006 falls at 14:20 on 31 January, after the midnight bound a `BETWEEN` implies
- customer 5 has never ordered, and only a genuine outer join keeps them

A trap that needs a million rows is a trap you cannot reason about. All of these are
checkable by hand, which is the point: the explanation and the data can both be
verified in a couple of minutes.

## Running it

Python 3.10+ and PyYAML. No database server — the fixture is built in memory from
`schema.sql` for every query, so no case can affect another.

```bash
pip install -r requirements.txt
python run_benchmark.py                  # all cases
python run_benchmark.py --case 02        # one case
python run_benchmark.py --case 02 --show # with result sets and explanation
```

## Layout

```
schema.sql                     fixture: DDL plus a deterministic seed
cases/joins.yaml               01, 02, 03, 06, 12
cases/aggregation.yaml         05, 07, 08, 11
cases/windows_and_types.yaml   04, 09, 10
run_benchmark.py               runner and differ
```

Cases are data, not code, so adding one means writing YAML: a task, a reference, a
variant, and an explanation. The runner will tell you immediately if your new trap
does not actually fire.

## Scope

SQLite dialect. Most of these are ANSI behaviour and port unchanged — the NULL
semantics in 02, the frame defaults in 04, the aggregate NULL handling in 05. Two are
dialect-sensitive and worth knowing as such: integer division in 09 behaves this way in
PostgreSQL too but not in every engine, and the timestamp comparison in 10 depends on
the column type the engine actually stores.

## Licence

MIT.
