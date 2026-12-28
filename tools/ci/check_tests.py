#!/usr/bin/env python3
"""Decide whether a test run is acceptable, from its .trx file and the known-failure list.

Usage: check_tests.py RESULTS.trx [--known tests/known_failures.txt]
       check_tests.py --self-test
"""
import argparse
import os
import sys
import tempfile
import xml.etree.ElementTree as ET
from pathlib import Path

NS = "{http://microsoft.com/schemas/VisualStudio/TeamTest/2010}"
DEFAULT_KNOWN = Path(__file__).resolve().parents[2] / "tests" / "known_failures.txt"


def read_known(path):
    lines = (l.split("#", 1)[0].strip() for l in Path(path).read_text(encoding="utf-8-sig").splitlines())
    return [l for l in lines if l]


def read_trx(path):
    """Return (list of (name, outcome), list of run-level problems)."""
    root = ET.parse(path).getroot()
    names = {}
    for test in root.iter(NS + "UnitTest"):
        method = test.find(NS + "TestMethod")
        if method is not None:
            cls = method.get("className", "").split(",")[0]
            name = method.get("name", "").split("(")[0]
            names[test.get("id")] = name if name.startswith(cls + ".") else f"{cls}.{name}"
    results = []
    for r in root.iter(NS + "UnitTestResult"):
        name = names.get(r.get("testId")) or r.get("testName", "").split("(")[0]
        results.append((name, r.get("outcome", "NotExecuted")))
    problems = []
    summary = root.find(NS + "ResultSummary")
    if summary is None:
        problems.append("the trx has no result summary")
    else:
        if summary.get("outcome") not in ("Completed", "Passed", "Failed"):
            problems.append(f"run outcome is {summary.get('outcome')}")
        counters = summary.find(NS + "Counters")
        if counters is not None and int(counters.get("total", 0)) != len(results):
            problems.append(f"trx counts {counters.get('total')} tests but holds {len(results)} results")
        for info in summary.iter(NS + "RunInfo"):
            text = "".join(info.itertext())
            if "test run was aborted" in text.lower() or "test host process crashed" in text.lower():
                problems.append("the test run was aborted")
    return results, problems


def evaluate(results, known, problems=()):
    """Return (errors, totals, known failures seen). No errors means the run is acceptable."""
    errors = list(problems)
    totals = {"total": len(results), "passed": 0, "failed": 0, "skipped": 0}
    seen = []
    if not results:
        errors.append("no tests ran")
    for name, outcome in results:
        if outcome == "Passed":
            totals["passed"] += 1
            if name in known:
                errors.append(f"listed test passed, remove it from the list: {name}")
        elif outcome == "Failed":
            totals["failed"] += 1
            if name in known:
                seen.append(name)
            else:
                errors.append(f"unexpected failure: {name}")
        else:
            totals["skipped"] += 1
            errors.append(f"test skipped or not run ({outcome}): {name}")
    ran = {name for name, _ in results}
    errors += [f"listed test is missing from the run: {n}" for n in known if n not in ran]
    return errors, totals, sorted(set(seen))


def report(errors, totals, seen):
    line = "Tests: {total} total, {passed} passed, {failed} failed, {skipped} skipped".format(**totals)
    verdict = "FAIL" if errors else "PASS"
    print(line)
    for name in seen:
        print(f"known failure: {name}")
    for e in errors:
        print(f"ERROR: {e}")
    print(f"check_tests: {verdict}")
    path = os.environ.get("GITHUB_STEP_SUMMARY")
    if path:
        md = [f"### Physics tests: {verdict}", "", line, ""]
        md += [f"- known failure: `{n}`" for n in seen] + [f"- **{e}**" for e in errors]
        with open(path, "a", encoding="utf-8") as f:
            f.write("\n".join(md) + "\n")


def check(trx, known_path):
    try:
        known = read_known(known_path)
        results, problems = read_trx(trx)
    except (OSError, ET.ParseError, ValueError) as e:
        known, results, problems = [], [], [f"cannot read input: {e}"]
    errors, totals, seen = evaluate(results, known, problems)
    report(errors, totals, seen)
    return 1 if errors else 0


def sample_trx(tests, summary="Failed", total=None):
    defs, res = [], []
    for i, (name, outcome) in enumerate(tests):
        cls, method = name.rsplit(".", 1)
        defs.append(f'<UnitTest id="{i}"><TestMethod className="{cls}" name="{method}"/></UnitTest>')
        res.append(f'<UnitTestResult testId="{i}" testName="{name}" outcome="{outcome}"/>')
    return (f'<TestRun xmlns="{NS[1:-1]}"><Results>{"".join(res)}</Results>'
            f'<TestDefinitions>{"".join(defs)}</TestDefinitions><ResultSummary outcome="{summary}">'
            f'<Counters total="{len(tests) if total is None else total}"/></ResultSummary></TestRun>')


def self_test():
    os.environ.pop("GITHUB_STEP_SUMMARY", None)
    k1, k2, ok = "N.A.Known1", "N.B.Known2", "N.A.Fine"
    base = [(ok, "Passed"), (k1, "Failed"), (k2, "Failed")]
    cases = [
        ("only listed failures", sample_trx(base), 0),
        ("unlisted failure", sample_trx([(ok, "Failed")] + base[1:]), 1),
        ("listed test passed", sample_trx([(ok, "Passed"), (k1, "Passed"), (k2, "Failed")]), 1),
        ("listed test missing", sample_trx(base[:2]), 1),
        ("listed test not run", sample_trx(base[:2] + [(k2, "NotExecuted")]), 1),
        ("skipped test", sample_trx(base + [("N.A.Skip", "NotExecuted")]), 1),
        ("no tests", sample_trx([], "Completed"), 1),
        ("aborted run", sample_trx(base, "Aborted"), 1),
        ("results missing from trx", sample_trx(base, total=9), 1),
        ("broken file", "<TestRun", 1),
    ]
    bad = 0
    with tempfile.TemporaryDirectory() as tmp:
        known = Path(tmp) / "known.txt"
        known.write_text(f"# comment\n{k1}  # KL\n\n{k2}\n", encoding="utf-8")
        for label, xml, want in cases:
            trx = Path(tmp) / "r.trx"
            trx.write_text(xml, encoding="utf-8")
            print(f"--- {label}")
            got = check(trx, known)
            if got != want:
                bad += 1
                print(f"self-test mismatch: {label}: expected {want}, got {got}")
    print(f"self-test: {len(cases)} cases, {bad} failed")
    return 1 if bad else 0


def main():
    ap = argparse.ArgumentParser(description=__doc__)
    ap.add_argument("trx", nargs="?")
    ap.add_argument("--known", default=DEFAULT_KNOWN)
    ap.add_argument("--self-test", action="store_true")
    a = ap.parse_args()
    if a.self_test:
        return self_test()
    if not a.trx:
        ap.error("give a .trx file or --self-test")
    return check(a.trx, a.known)


if __name__ == "__main__":
    sys.exit(main())
