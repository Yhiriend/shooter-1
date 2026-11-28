#!/usr/bin/env python3
"""Resumen de balance a partir de los JSON Lines de tools/balance_sim.gd.

Uso: python3 tools/balance_report.py archivo1.jsonl [archivo2.jsonl ...]
Solo usa la biblioteca estándar.
"""
import json
import sys
from collections import Counter, defaultdict

WEAPON_NAMES = {"pistol": "Pistola", "shotgun": "Escopeta", "rifle": "Rifle"}
CHAR_NAMES = {"mochi": "Mochi", "pip": "Pip", "tofu": "Tofu", "capi": "Capi"}


def pct(a, b):
    return f"{100.0 * a / b:5.1f} %" if b else "   -  "


def load(paths):
    rounds, kills, matches = [], [], []
    for path in paths:
        with open(path) as f:
            for line in f:
                line = line.strip()
                if not line:
                    continue
                d = json.loads(line)
                {"round": rounds, "kill": kills, "match": matches}[d["type"]].append(d)
    return rounds, kills, matches


def buy_state(players, team):
    """eco: todos con pistola; full: todos con arma comprada; mixed: el resto."""
    weapons = [p["weapon"] for p in players.values() if p["team"] == team]
    if all(w == "pistol" for w in weapons):
        return "eco"
    if all(w != "pistol" for w in weapons):
        return "full"
    return "mixed"


def main(paths):
    rounds, kills, matches = load(paths)
    print(f"Partidas: {len(matches)}   Rondas: {len(rounds)}   Bajas: {len(kills)}\n")

    # --- Rondas ---
    atk_wins = sum(1 for r in rounds if r["winner"] == r["attacker"])
    planted = [r for r in rounds if r["planted"]]
    planted_atk = sum(1 for r in planted if r["winner"] == r["attacker"])
    print("== Rondas ==")
    print(f"Ganan los atacantes:            {pct(atk_wins, len(rounds))}")
    print(f"Se siembra:                     {pct(len(planted), len(rounds))}")
    print(f"Si se siembra, ganan atacantes: {pct(planted_atk, len(planted))}")
    durs = [r["duration"] for r in rounds]
    if durs:
        print(f"Duración media de la acción:    {sum(durs) / len(durs):5.1f} s")
    print("Cómo terminan:")
    for reason, n in Counter(r["reason"] for r in rounds).most_common():
        print(f"  {reason:32s} {pct(n, len(rounds))}")
    if matches:
        avg = sum(sum(m["score"]) for m in matches) / len(matches)
        print(f"Rondas por partida (media):     {avg:5.1f}")

    # --- Pawtners ---
    print("\n== Pawtners ==")
    print(f"{'':8s} {'rondas':>7s} {'gana':>8s} {'ataca':>8s} {'defiende':>9s} {'K/D':>6s} {'bajas/ronda':>12s}")
    stats = defaultdict(lambda: Counter())
    for r in rounds:
        for cid, p in r["players"].items():
            s = stats[cid]
            s["rounds"] += 1
            won = r["winner"] == p["team"]
            s["wins"] += won
            role = "atk" if p["team"] == r["attacker"] else "def"
            s[role] += 1
            s[role + "_wins"] += won
            s["kills"] += p["kills"]
            s["deaths"] += p["deaths"]
    for cid in sorted(stats):
        s = stats[cid]
        kd = s["kills"] / max(s["deaths"], 1)
        print(f"{CHAR_NAMES.get(cid, cid):8s} {s['rounds']:7d} {pct(s['wins'], s['rounds']):>8s} "
              f"{pct(s['atk_wins'], s['atk']):>8s} {pct(s['def_wins'], s['def']):>9s} {kd:6.2f} "
              f"{s['kills'] / max(s['rounds'], 1):12.2f}")

    # --- Armas ---
    print("\n== Armas ==")
    owned = Counter()
    wk = Counter()
    wd = Counter()
    for r in rounds:
        for p in r["players"].values():
            owned[p["weapon"]] += 1
            wk[p["weapon"]] += p["kills"]
            wd[p["weapon"]] += p["deaths"]
    dist = defaultdict(list)
    for k in kills:
        if "killer_weapon" in k:
            dist[k["killer_weapon"]].append(k["distance"])
    print(f"{'':9s} {'uso':>7s} {'K/D':>6s} {'bajas/ronda':>12s} {'distancia media':>16s}")
    for w in ["pistol", "shotgun", "rifle"]:
        d = dist.get(w, [])
        print(f"{WEAPON_NAMES[w]:9s} {pct(owned[w], sum(owned.values())):>7s} {wk[w] / max(wd[w], 1):6.2f} "
              f"{wk[w] / max(owned[w], 1):12.2f} {(sum(d) / len(d) if d else 0):13.1f} m")
    print("Duelos (quién mata a quién; fila = arma del que mata):")
    duel = Counter((k["killer_weapon"], k["victim_weapon"]) for k in kills if "killer_weapon" in k)
    header = "".join(f"{WEAPON_NAMES[w]:>10s}" for w in ["pistol", "shotgun", "rifle"])
    print(f"{'':10s}{header}")
    for a in ["pistol", "shotgun", "rifle"]:
        row = "".join(f"{duel[(a, b)]:10d}" for b in ["pistol", "shotgun", "rifle"])
        print(f"{WEAPON_NAMES[a]:10s}{row}")
    print("Ventaja en cada cruce (bajas de la fila / total entre las dos):")
    for a, b in [("pistol", "shotgun"), ("pistol", "rifle"), ("shotgun", "rifle")]:
        ab, ba = duel[(a, b)], duel[(b, a)]
        print(f"  {WEAPON_NAMES[a]} contra {WEAPON_NAMES[b]}: {pct(ab, ab + ba)} ({ab} a {ba})")

    # --- Economía ---
    print("\n== Economía ==")
    by_state = defaultdict(Counter)
    leftover = []
    for r in rounds:
        for team in (0, 1):
            st = buy_state(r["players"], team)
            by_state[st]["n"] += 1
            by_state[st]["wins"] += r["winner"] == team
        for p in r["players"].values():
            if p["weapon"] != "pistol" or p["shield"] >= 0:
                leftover.append(p["credits_after_buy"])
    total = sum(v["n"] for v in by_state.values())
    for st, label in [("eco", "Ahorro (todos con pistola)"), ("mixed", "Compra parcial"), ("full", "Compra completa")]:
        v = by_state[st]
        print(f"{label:28s} {pct(v['n'], total)} de las rondas, gana {pct(v['wins'], v['n'])}")
    if leftover:
        print(f"Croquetas que sobran tras comprar (media): {sum(leftover) / len(leftover):6.0f}")
    starts = defaultdict(list)
    for r in rounds:
        for p in r["players"].values():
            starts[min(r["round"], 6)].append(p["credits_start"])
    print("Croquetas al empezar la ronda (media):", "  ".join(
        f"R{k if k < 6 else '6+'}: {sum(v) / len(v):.0f}" for k, v in sorted(starts.items())))

    # --- Habilidades ---
    print("\n== Habilidades (usos por ronda jugada con ese Pawtner) ==")
    uses = Counter()
    for r in rounds:
        for key, n in r["abilities"].items():
            uses[key] += n
    for cid in sorted(stats):
        parts = [f"{slot}: {uses[f'{cid}_{slot}'] / max(stats[cid]['rounds'], 1):.2f}" for slot in "CQEX"]
        print(f"{CHAR_NAMES.get(cid, cid):8s} " + "   ".join(parts))

    # --- Dificultad ---
    diffs = Counter(tuple(m["difficulty"]) for m in matches)
    if len(diffs) > 1 or any(d[0] != d[1] for d in diffs):
        print("\n== Dificultad (equipo 0 contra equipo 1) ==")
        for d in diffs:
            ms = [m for m in matches if tuple(m["difficulty"]) == d]
            rs = [r for r in rounds if tuple(r["difficulty"]) == d]
            w0 = sum(1 for m in ms if m["winner"] == 0)
            r0 = sum(1 for r in rs if r["winner"] == 0)
            print(f"  {d[0]:>6s} contra {d[1]:<6s}: partidas {pct(w0, len(ms))} para el equipo 0, "
                  f"rondas {pct(r0, len(rs))}  ({len(ms)} partidas)")


if __name__ == "__main__":
    main(sys.argv[1:])
