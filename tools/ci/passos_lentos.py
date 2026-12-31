"""Mostra em que passo os testes de interface gastaram tempo, e quem usava o processador.

Uso: passos_lentos.py testes-simulador.log [pasta do vigiar.py]

O xcodebuild numera cada passo com o tempo desde o início do teste ("t = 12.34s Swipe up…"). Uma espera
longa com o app ocupado é defeito do app, mesmo que o teste passe.
"""

import datetime
import json
import pathlib
import re
import sys

STEP = re.compile(r"^\s*t =\s*([\d.]+)s\s+(.*)$")
STARTED = re.compile(r"Start Test at (\d{4}-\d\d-\d\d \d\d:\d\d:\d\d\.\d+)")
BEGIN = re.compile(r"^Test Case '-\[(?:\w+\.)?\w+ (\w+)\]' started")
END = re.compile(r"^Test Case '-\[(?:\w+\.)?\w+ (\w+)\]' \w+ \(([\d.]+) seconds\)")
SLOW = 5.0


def usage(folder: pathlib.Path | None) -> list[tuple[float, dict[str, float]]]:
    path = folder / "processos.jsonl" if folder else None
    if not path or not path.exists():
        return []
    samples = [json.loads(line) for line in path.read_text(encoding="utf-8").splitlines() if line.endswith("}")]
    return [(sample["t"], dict(sample["top"])) for sample in samples]


def busiest(samples: list[tuple[float, dict[str, float]]], begin: float, end: float) -> str:
    inside = [shares for time, shares in samples if begin <= time <= end + 1]
    if not inside:
        return ""
    names = {name for shares in inside for name in shares}
    average = {name: sum(shares.get(name, 0) for shares in inside) / len(inside) for name in names}
    top = sorted(average.items(), key=lambda item: -item[1])[:4]
    return " | " + ", ".join(f"{name} {share:.0%}" for name, share in top)


def main() -> None:
    folder = pathlib.Path(sys.argv[2]) if len(sys.argv) > 2 else None
    samples = usage(folder)
    test, start, previous = "", 0.0, None

    def report(until: float) -> None:
        if previous and until - previous[0] >= SLOW:
            who = busiest(samples, start + previous[0], start + until)
            print(f"  {until - previous[0]:4.0f} s  {test}, t = {previous[0]:.0f} s: {previous[1][:110]}{who}")

    with open(sys.argv[1], encoding="utf-8", errors="replace") as log:
        for line in log:
            if begin := BEGIN.match(line):
                test, previous = begin[1], None
            elif step := STEP.match(line):
                if stamp := STARTED.search(step[2]):
                    start = datetime.datetime.fromisoformat(stamp[1]).timestamp()
                report(float(step[1]))
                previous = (float(step[1]), step[2].strip())
            elif end := END.match(line):
                report(float(end[2]))
                print(f"{end[1]}: {float(end[2]):.0f} s")
                previous = None

    for stack in sorted(folder.glob("pilha-*.txt")) if folder else []:
        lines = stack.read_text(encoding="utf-8", errors="replace").splitlines()
        top = next((i for i, line in enumerate(lines) if line.startswith("Sort by top of stack")), len(lines))
        print(f"\nApp ocupado ({stack.name}): onde parou mais vezes, e o que era código do app")
        print("\n".join(line[:160] for line in lines[top + 1:top + 13]))
        print("\n".join(line.strip()[-160:] for line in [l for l in lines[:top] if "(in BandApp" in l][:30]))


if __name__ == "__main__":
    main()
