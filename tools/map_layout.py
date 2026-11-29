#!/usr/bin/env python3
"""Generador del Huerto Lunar: arma la cuadrícula por regiones y mide los tiempos de recorrido.

Uso: python tools/map_layout.py          (imprime el LAYOUT para maps/huerto_lunar.gd y los tiempos)

Leyenda (igual que HuertoLunar): W valla, # cobertura alta, : cobertura baja, A/B macetas,
M centro, d spawn defensores, a spawn atacantes, . suelo.
Los tiempos se calculan con A* en 8 direcciones (sin cortar esquinas, como los bots) y la
velocidad de carrera de los Pawtners (5,5 m/s; 1 celda = 1 m).
"""
import heapq
import math

COLS, ROWS = 56, 36
RUN_SPEED = 5.5

g = [["." for _ in range(COLS)] for _ in range(ROWS)]


def rect(c0, r0, c1, r1, ch):
    """Rellena el rectángulo [c0..c1] x [r0..r1] (inclusive)."""
    for r in range(r0, r1 + 1):
        for c in range(c0, c1 + 1):
            g[r][c] = ch


def cells(ch, pts):
    for c, r in pts:
        g[r][c] = ch


# Valla.
rect(0, 0, COLS - 1, 0, "W")
rect(0, ROWS - 1, COLS - 1, ROWS - 1, "W")
rect(0, 0, 0, ROWS - 1, "W")
rect(COLS - 1, 0, COLS - 1, ROWS - 1, "W")

# Spawns: defensores arriba al centro, atacantes abajo al centro.
rect(23, 1, 32, 3, "d")
rect(23, 32, 32, 34, "a")

# Macetas lejos una de otra (centros a ~40 m): A a la izquierda, B a la derecha.
rect(2, 8, 13, 15, "A")
rect(42, 8, 53, 15, "B")

# Centro (invernadero), con paredes que dejan dos accesos por lado.
rect(21, 15, 34, 22, "M")

# --- Paredes altas que dan forma a las rutas ---
# Banda superior: el paso directo entre macetas por arriba queda cortado por dos setos;
# los defensores rotan bajando por el centro (más largo) o rodeando por el spawn.
rect(15, 4, 20, 4, "#")
rect(35, 4, 40, 4, "#")
rect(15, 5, 15, 9, "#")
rect(40, 5, 40, 9, "#")
# Muro entre la banda superior y el centro (aberturas en las columnas 21-22 y 33-34).
rect(17, 12, 20, 12, "#")
rect(23, 12, 32, 12, "#")
rect(35, 12, 38, 12, "#")
# Paredes del invernadero (accesos al oeste y este en filas 17-18 y 20).
rect(20, 14, 20, 16, "#")
rect(20, 19, 20, 19, "#")
rect(20, 21, 20, 23, "#")
rect(35, 14, 35, 16, "#")
rect(35, 19, 35, 19, "#")
rect(35, 21, 35, 23, "#")
rect(23, 23, 26, 23, "#")
rect(29, 23, 32, 23, "#")
# Muros largos que separan los pasillos A y B de la zona media (abajo).
rect(16, 18, 16, 30, "#")
rect(39, 18, 39, 30, "#")
rect(17, 26, 21, 26, "#")
rect(34, 26, 38, 26, "#")
# Borde sur de las macetas: dos entradas por maceta (pasillo y lateral).
rect(2, 17, 7, 17, "#")
rect(11, 17, 13, 17, "#")
rect(42, 17, 44, 17, "#")
rect(48, 17, 53, 17, "#")
rect(14, 13, 14, 16, "#")
rect(41, 13, 41, 16, "#")

# --- Coberturas dentro de macetas y pasillos ---
cells("#", [(5, 10), (6, 10), (10, 13), (49, 10), (50, 10), (45, 13)])
cells(":", [(8, 11), (9, 11), (4, 14), (46, 11), (47, 11), (51, 14)])
cells("#", [(25, 18), (30, 20)])
cells(":", [(27, 16), (28, 21), (22, 19), (33, 18)])
cells("#", [(6, 22), (7, 22), (11, 25), (48, 22), (49, 22), (44, 25)])
cells(":", [(4, 27), (13, 21), (51, 27), (42, 21), (9, 29), (46, 29)])
cells("#", [(26, 28), (29, 28), (22, 30), (33, 30)])
cells(":", [(27, 25), (28, 25), (19, 9), (36, 9), (24, 7), (31, 7)])
# Bloque en medio de la banda superior: corta la línea de visión directa entre macetas
# (el GDD pide ninguna línea abierta de más de 18 m) y alarga un poco la rotación.
rect(26, 8, 29, 11, "#")
cells(":", [(21, 10), (34, 10)])
cells("#", [(21, 6), (34, 6)])


def solid(c, r):
    return g[r][c] in "W#:"


def astar(start, goal):
    """Longitud (m) del camino más corto, 8 direcciones sin cortar esquinas."""
    openq = [(0.0, start)]
    best = {start: 0.0}
    while openq:
        _, cur = heapq.heappop(openq)
        if cur == goal:
            return best[cur]
        c, r = cur
        for dc in (-1, 0, 1):
            for dr in (-1, 0, 1):
                if dc == 0 and dr == 0:
                    continue
                n = (c + dc, r + dr)
                if solid(*n):
                    continue
                if dc and dr and (solid(c + dc, r) or solid(c, r + dr)):
                    continue
                cost = best[cur] + (math.sqrt(2) if dc and dr else 1.0)
                if cost < best.get(n, 1e9):
                    best[n] = cost
                    h = math.hypot(goal[0] - n[0], goal[1] - n[1])
                    heapq.heappush(openq, (cost + h, n))
    return math.inf


def center(ch):
    pts = [(c, r) for r in range(ROWS) for c in range(COLS) if g[r][c] == ch]
    cx = sum(p[0] for p in pts) / len(pts)
    cy = sum(p[1] for p in pts) / len(pts)
    return min(pts, key=lambda p: (p[0] - cx) ** 2 + (p[1] - cy) ** 2)


if __name__ == "__main__":
    print("const LAYOUT: Array[String] = [")
    for row in g:
        print('\t"%s",' % "".join(row))
    print("]")
    d, a, A, B, M = (center(x) for x in "daABM")
    for name, (s, t) in {
        "atacantes -> A": (a, A), "atacantes -> B": (a, B), "atacantes -> centro": (a, M),
        "defensores -> A": (d, A), "defensores -> B": (d, B),
        "rotación A <-> B": (A, B), "A <-> centro": (A, M),
    }.items():
        m = astar(s, t)
        print("%-22s %5.1f m  %4.1f s" % (name, m, m / RUN_SPEED))
