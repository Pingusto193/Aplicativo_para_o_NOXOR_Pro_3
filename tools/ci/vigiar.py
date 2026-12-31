"""Anota, a cada 3 segundos, quais programas usam o processador, e a pilha do app quando ele não para.

Uso: vigiar.py pasta   (fica rodando; encerre com kill)

O projeto é desenvolvido sem um Mac. Quando um teste demora, é assim que se descobre se o app ficou
ocupado, o que gastaria bateria no iPhone, ou se foi só o simulador. Quem lê é passos_lentos.py.
"""

import json
import pathlib
import subprocess
import sys
import time

APP = "BandApp"
INTERVAL = 3
BUSY = 0.8
MOST_STACKS = 4


def cpu_times() -> dict[int, tuple[str, float]]:
    listing = subprocess.run(["ps", "-Ao", "pid,time,comm"], capture_output=True, text=True).stdout
    times = {}
    for line in listing.splitlines()[1:]:
        fields = line.split(None, 2)
        # Um processo que acabou de morrer aparece sem nome.
        if len(fields) < 3:
            continue
        pid, elapsed, name = fields
        seconds = 0.0
        for part in elapsed.split(":"):
            seconds = seconds * 60 + float(part)
        times[int(pid)] = (name.strip().rsplit("/", 1)[-1], seconds)
    return times


def main() -> None:
    folder = pathlib.Path(sys.argv[1])
    folder.mkdir(parents=True, exist_ok=True)
    previous, before = cpu_times(), time.time()
    streak = stacks = 0
    with open(folder / "processos.jsonl", "w", encoding="utf-8", buffering=1) as log:
        while True:
            time.sleep(INTERVAL)
            current, now = cpu_times(), time.time()
            shares: dict[str, float] = {}
            busy_app = None
            for pid, (name, seconds) in current.items():
                share = (seconds - previous.get(pid, (name, 0.0))[1]) / (now - before)
                shares[name] = shares.get(name, 0) + share
                if name == APP and share >= BUSY:
                    busy_app = pid
            top = sorted(shares.items(), key=lambda item: -item[1])[:6]
            log.write(json.dumps({"t": now, "top": [(name, round(share, 2)) for name, share in top]}) + "\n")
            previous, before = current, now

            streak = streak + 1 if busy_app else 0
            if streak >= 2 and stacks < MOST_STACKS:
                stacks += 1
                stack = folder / f"pilha-{stacks}.txt"
                # Sem esperar: com a máquina ocupada, a pilha demora, e o registro não pode parar.
                subprocess.Popen(["sudo", "-n", "sample", str(busy_app), "1", "-file", str(stack)],
                                 stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)


if __name__ == "__main__":
    main()
