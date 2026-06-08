import numpy as np
import matplotlib
matplotlib.use("Agg")
import matplotlib.pyplot as plt
from matplotlib.patches import Polygon as MplPolygon
from matplotlib.lines import Line2D

# Boehm-Turner 5-axis simplified model (slide 28, wyklad 7).
# Rings 1..5 along each axis: ring 1 (near center) = metodyki zwinne,
# ring 5 (brzeg) = metodyki zdyscyplinowane.

# axes_labels = ["Osoby", "Dynamika", "Kultura", "Rozmiar", "Krytyczność"]
axes_labels = ["Osoby", "Krytyczność", "Rozmiar", "Kultura", "Dynamika"]

ring_labels = {
    "Krytyczność": ["wygoda", "niekl.\nfundusze", "kl.\nfundusze", "1\nżycie", "wiele\nżyć"],
    "Rozmiar":     ["3", "10", "30", "100", "300"],
    "Dynamika":    ["50%", "30%", "10%", "5%", "1%"],
    "Kultura":     ["90%", "70%", "50%", "30%", "10%"],
    "Osoby":       ["40%-15%", "30%-20%", "20%-25%", "10%-30%", "0%-35%"],
}

# Project assessment: ring index 1..5 per axis (1 = agile extreme).
project = {
    "Krytyczność": 2,   # utrata komfortu / srodkow uznaniowych
    "Rozmiar": 1,       # 2 osoby (<=3)
    "Dynamika": 2,      # ~30% zmian wymagan / miesiac
    "Kultura": 2,       # ~70% nastawienie na elastycznosc
    "Osoby": 3,         # studenci, niewielu na poziomie 2&3 -> w strone planu
}

N = len(axes_labels)
angles = np.linspace(np.pi / 2, np.pi / 2 + 2 * np.pi, N, endpoint=False)

fig = plt.figure(figsize=(8.4, 8.8))
ax = fig.add_subplot(111, polar=True)
ax.set_theta_zero_location("E")
ax.set_theta_direction(1)
ax.set_ylim(0, 6.2)
ax.set_yticklabels([])
ax.set_xticks([])
ax.spines["polar"].set_visible(False)
ax.grid(False)

# concentric pentagon grid rings (1..5)
for r in range(1, 6):
    ts = list(angles) + [angles[0]]
    rs = [r] * (N + 1)
    ax.plot(ts, rs, color="#c2c2c2", lw=0.8, zorder=1)

# radial spokes
for a in angles:
    ax.plot([a, a], [0, 5], color="#c2c2c2", lw=0.8, zorder=1)

# agile home ground (shaded inner region)
home_r = 2.4
ts = list(angles) + [angles[0]]
rs = [home_r] * (N + 1)
ax.fill(ts, rs, color="#2e7d32", alpha=0.10, zorder=2)
ax.plot(ts, rs, color="#2e7d32", lw=1.2, ls="--", alpha=0.6, zorder=2)

# project polygon
proj_r = [project[lbl] for lbl in axes_labels]
ts_p = list(angles) + [angles[0]]
rs_p = proj_r + [proj_r[0]]
ax.fill(ts_p, rs_p, color="#1565c0", alpha=0.22, zorder=3)
ax.plot(ts_p, rs_p, color="#1565c0", lw=2.4, marker="o", ms=7, zorder=4)

# ring value labels (rings 1..5)
for a, lbl in zip(angles, axes_labels):
    for i in range(5):
        ax.text(a, i + 1, ring_labels[lbl][i], fontsize=7, ha="center", va="center",
                color="#555555", zorder=5,
                bbox=dict(boxstyle="round,pad=0.12", fc="white", ec="none", alpha=0.9))

# axis (criterion) titles outside the rings
for a, lbl in zip(angles, axes_labels):
    ax.text(a, 5.85, lbl, fontsize=13, fontweight="bold", ha="center", va="center",
            color="#222222")

# center marker
ax.plot([0], [0], marker="o", ms=4, color="#888888", zorder=6)

legend_elems = [
    Line2D([0], [0], color="#1565c0", lw=2.4, marker="o", ms=7, label="Ocena projektu"),
    MplPolygon([(0, 0)], closed=True, fc="#2e7d32", alpha=0.25, ec="#2e7d32",
               ls="--", label="Obszar metodyk zwinnych"),
]
ax.legend(handles=legend_elems, loc="lower center", bbox_to_anchor=(0.5, -0.10),
          ncol=2, frameon=False, fontsize=10)

fig.suptitle("Ocena projektu wg modelu uproszczonego (5 kryteriów)",
             y=0.975, fontsize=13, fontweight="bold")
fig.text(0.5, 0.935,
         "środek wykresu = metodyki zwinne     brzeg wykresu = metodyki zdyscyplinowane",
         ha="center", fontsize=9.5, color="#555555")

plt.subplots_adjust(top=0.90, bottom=0.06)
out = "./radar_5_kryteriow.png"
plt.savefig(out, dpi=150, bbox_inches="tight")
print("saved", out)
