"""Generate the seven print figures from complete, measured runs.

From the repository root: python3 -B documentation/experiments/plot_results.py
"""
import argparse
import math
from pathlib import Path
from statistics import NormalDist, fmean
from tempfile import TemporaryDirectory

import cairo

from measurements import AGENTS, PERFORMANCE, read_battles, read_cpu, read_performance, write_summary

WIDTH = 150 * 72 / 25.4  # 150 mm, i.e. the thesis text width, in PDF points
PNG_WIDTH = 2400
INK = "152D41"
MUTED = "3E566A"
GRID = "D1DBE2"
BLUE = "005E93"
RUST = "A44107"
WHITE = "FFFFFF"


def number(value, digits=None):
    if value is None:
        return "—"
    text = f"{value:g}" if digits is None else f"{value:.{digits}f}"
    return text.replace(".", ",")


def ceiling(value):
    """Round a nonnegative axis maximum up to a legible pair of ticks."""
    if value == 0:
        return 1
    base = 10 ** math.floor(math.log10(value))
    return next(base * m for m in (1, 1.2, 1.5, 2, 2.5, 3, 4, 5, 6, 8, 10)
                if base * m >= value)


def wilson(wins, n):
    """Pointwise 95% Wilson score interval for a proportion, in percent."""
    z = NormalDist().inv_cdf(0.975)
    centre = wins + z * z / 2
    radius = z * math.sqrt(wins * (n - wins) / n + z * z / 4)
    return (max(0, 100 * (centre - radius) / (n + z * z)),
            min(100, 100 * (centre + radius) / (n + z * z)))


def smooth(values):
    """Centred windows only: no padding, extrapolation or shortened endpoints."""
    return [fmean(values[k-1:k+2]) for k in range(1, len(values) - 1)]


class Figure:
    """Draw once in physical units; replay the same glyphs and paths for PDF and PNG."""

    def __init__(self, title, note, height):
        self.title, self.height = title, height
        self.page = cairo.RecordingSurface(cairo.CONTENT_COLOR_ALPHA, (0, 0, WIDTH, height))
        self.ctx = cairo.Context(self.page)
        options = cairo.FontOptions()
        options.set_hint_metrics(cairo.HINT_METRICS_OFF)
        options.set_hint_style(cairo.HINT_STYLE_NONE)
        self.ctx.set_font_options(options)
        self.color(WHITE)
        self.ctx.paint()
        self.bounds = []
        self.text(4, 12, title, 11.5, bold=True)
        self.text(WIDTH - 4, 12, note, 9, MUTED, align="right")
        self.line(4, 23, WIDTH - 4, 23, INK, 0.75)

    def color(self, rgb):
        self.ctx.set_source_rgb(*(v / 255 for v in bytes.fromhex(rgb)))

    def text(self, x, y, label, size=8.5, color=INK, bold=False, align="left"):
        c = self.ctx
        c.select_font_face("Arial", cairo.FONT_SLANT_NORMAL,
                           cairo.FONT_WEIGHT_BOLD if bold else cairo.FONT_WEIGHT_NORMAL)
        c.set_font_size(size)
        e = c.text_extents(label)
        left = x - e.width * {"left": 0, "center": 0.5, "right": 1}[align]
        top = y - e.height / 2
        right, bottom = left + e.width, top + e.height
        if not (0 <= left < right <= WIDTH and 0 <= top < bottom <= self.height):
            raise ValueError(f"{self.title}: clipped label {label!r}")
        for x0, y0, x1, y1, other in self.bounds:
            if left < x1 and right > x0 and top < y1 and bottom > y0:
                raise ValueError(f"{self.title}: overlapping labels {label!r}, {other!r}")
        self.bounds.append((left, top, right, bottom, label))
        self.color(color)
        c.move_to(left - e.x_bearing, top - e.y_bearing)
        c.show_text(label)

    def block(self, x, y, lines):
        for i, label in enumerate(lines):
            self.text(x, y + 10.5 * (i - (len(lines) - 1) / 2), label, 8.7,
                      MUTED if label.startswith("[") else INK, bold=not label.startswith("["))

    def path(self, points, color, width=1.3, dashed=False):
        c = self.ctx
        self.color(color)
        c.set_line_width(width)
        c.set_line_join(cairo.LINE_JOIN_ROUND)
        c.set_dash((4, 2.5) if dashed else ())
        c.move_to(*points[0])
        for p in points[1:]:
            c.line_to(*p)
        c.stroke()

    def line(self, x0, y0, x1, y1, color=GRID, width=0.5):
        self.path([(x0, y0), (x1, y1)], color, width)

    def marker(self, x, y, color=BLUE, r=2.4, diamond=False):
        c = self.ctx
        c.new_path()  # A preceding text label leaves a current point; arcs must start afresh.
        if diamond:
            c.move_to(x, y - r)
            c.line_to(x + r, y)
            c.line_to(x, y + r)
            c.line_to(x - r, y)
            c.close_path()
        else:
            c.arc(x, y, r, 0, 2 * math.pi)
        self.color(WHITE if diamond else color)
        c.fill_preserve()
        self.color(color if diamond else WHITE)
        c.set_dash(())
        c.set_line_width(1.25 if diamond else 0.55)
        c.stroke()

    def axis(self, label, top, height, maximum, xs, parts=2):
        """One unit and one vertical scale per strip."""
        self.block(4, top + height / 2, label)
        for x in xs:
            self.line(x, top, x, top + height, "E1E7EC", 0.4)
        for i in range(parts + 1):
            ratio = i / parts
            y = top + (1 - ratio) * height
            self.text(xs[0] - 8, y, number(ratio * maximum), 8, MUTED, align="right")
            self.line(xs[0], y, xs[-1], y, GRID if ratio else "96ABB9", 0.55)
        return lambda value: top + height * (1 - value / maximum)

    def save(self, directory, name):
        pdf = cairo.PDFSurface(str(directory / (name + ".pdf")), WIDTH, self.height)
        pdf.set_metadata(cairo.PDF_METADATA_TITLE, self.title)
        pdf.set_metadata(cairo.PDF_METADATA_CREATE_DATE, "")
        scale = PNG_WIDTH / WIDTH
        png = cairo.ImageSurface(cairo.FORMAT_RGB24, PNG_WIDTH, math.ceil(scale * self.height))
        for surface, factor in ((pdf, 1), (png, scale)):
            ctx = cairo.Context(surface)
            ctx.set_source_rgb(1, 1, 1)
            ctx.paint()
            ctx.scale(factor, factor)
            ctx.set_source_surface(self.page)
            ctx.paint()
        pdf.finish()
        png.write_to_png(str(directory / (name + ".png")))
        png.finish()


def comparison(data):
    bravery = data["experiment"] == "bravery"
    title = "Odwaga a wynik starcia" if bravery else "Lojalność a wynik starcia"
    fig = Figure(title, f"6 na 6   |   n = {data['n']} starć", 225)
    names = ("Odważna", "Tchórzliwa") if bravery else ("Lojalna", "Nieposłuszna")
    for x, name, color in zip((10, 100), names, (BLUE, RUST)):
        fig.marker(x, 35, color, 3.2, color == RUST)
        fig.text(x + 9, 35, name, 9.2, color, bold=True)
    fig.text(WIDTH - 4, 35, f"Limit czasu: {data['timeouts']}    Obustronna eliminacja: {data['draws']}",
             8.7, MUTED, align="right")
    rows = [("win_pct", ("Zwycięstwa [%]",), 100, 0)]
    if bravery:
        rows.extend([
            ("mean_alive_on_win", ("Średnia liczba", "ocalałych", "po wygranej"), 6, 2),
            ("survive_plans_pct", ("Udział planów", "Survive [%]"), 100, 2)])
    else:
        distance = max(data["mean_escort_px_a"], data["mean_escort_px_b"])
        rows.extend([
            ("leader_survival_pct", ("Przeżywalność", "liderów [%]"), 100, 2),
            ("mean_escort_px", ("Średnia odległość", "eskorty od lidera", "[px]"), ceiling(distance), 2)])

    left, right = 115, 360
    for i, (metric, label, maximum, digits) in enumerate(rows):
        y = 62 + i * 54
        fig.block(4, y, label)
        ticks = next((parts for parts in (4, 3, 5) if maximum % parts == 0), 4)
        for tick in range(ticks + 1):
            x = left + (right - left) * tick / ticks
            fig.line(x, y - 12, x, y + 12)
            fig.text(x, y + 22, number(maximum * tick / ticks), 8, MUTED, align="center")
        for side, color, dy in (("a", BLUE, -6.5), ("b", RUST, 6.5)):
            value = data[f"{metric}_{side}"]
            cy = y + dy
            unit = "%" if metric.endswith("_pct") else ""
            if metric == "mean_alive_on_win" and value is not None:
                unit = f" (n={data['wins_' + side]})"
            fig.text(WIDTH - 4, cy, number(value, digits) + unit, 9.4, color, True, "right")
            if value is None:
                continue
            x = left + (right - left) * value / maximum
            fig.line(left, cy, right, cy, "DFE6EB", 0.65)
            if metric == "win_pct":
                a, b = wilson(data[f"wins_{side}"], data["n"])
                lo, hi = [left + (right - left) * v / 100 for v in (a, b)]
                fig.line(lo, cy, hi, cy, color, 1.5)
                for end in (lo, hi):
                    fig.line(end, cy - 2.6, end, cy + 2.6, color, 1)
            else:
                fig.line(left, cy, x, cy, "83B9D2" if side == "a" else "E7A47A", 4.2)
            fig.marker(x, cy, color, 3.4, side == "b")
    fig.line(4, 204, WIDTH - 4, 204)
    note = "Wąsy przy odsetkach zwycięstw: orientacyjne 95% przedziały Wilsona."
    if bravery and not min(data["wins_a"], data["wins_b"]):
        note = "Zwycięstwa: 95% przedziały Wilsona. Kreska oznacza brak wygranych do obliczenia średniej."
    fig.text(4, 215, note, 8.3, MUTED)
    return fig


def sensitivity(summary):
    data = [summary["sensitivity", k] for k in range(21)]
    fig = Figure("Agresja i strach a przebieg starcia", "6 na 6   |   21 profili po 5 starć", 453)
    fig.text(4, 35, "A    Wynik i stan obu band", 9.5, bold=True)
    for x, name, color in ((242, "Dynamiczna", BLUE), (344, "Kontrolna", RUST)):
        fig.path([(x - 11, 35), (x + 11, 35)], color, 1.3, color == RUST)
        fig.marker(x, 35, color, 2.7, color == RUST)
        fig.text(x + 16, 35, name, 9, color, bold=True)
    fig.text(4, 255, "B    Zachowanie bandy dynamicznej i czas starcia", 9.5, bold=True)
    xs = [94 + k * 15.6 for k in range(21)]
    rows = [
        (50, ("Zwycięstwa", "[%]"), "win_pct_a", 100),
        (118, ("Straty", "[%]"), "loss_pct", 100),
        (186, ("Pozostałe", "HP [%]"), "hp_pct", 100),
        (270, ("Czas w celu", "Survive [%]"), "survive_time_pct_a", None),
        (338, ("Średni czas", "starcia [s]"), "mean_duration_s", None)]
    for top, label, metric, maximum in rows:
        if maximum is None:
            maximum = ceiling(max(d[metric] for d in data))
        y = fig.axis(label, top, 50, maximum, xs[::5], parts=5 if metric == "win_pct_a" else 2)
        if metric == "win_pct_a":
            wins = [d[metric] for d in data]
            fig.path(list(zip(xs[1:-1], map(y, smooth(wins)))), INK, 1.65)
            for x, value in zip(xs, wins):
                fig.marker(x, y(value), BLUE, 2.8)
        else:
            both = metric in ("loss_pct", "hp_pct")
            keys = [metric + "_a", metric + "_b"] if both else [metric]
            color = INK if metric == "mean_duration_s" else BLUE
            curves = [[(x, y(d[key])) for x, d in zip(xs, data)] for key in keys]
            fig.path(curves[0], color, 1.25)
            if both:
                fig.path(curves[1], RUST, 1.25, dashed=True)
                for x, cy in curves[1]:
                    fig.marker(x, cy, RUST, 3.1, diamond=True)
            for k, (x, cy) in enumerate(curves[0]):
                coincident = both and abs(cy - curves[1][k][1]) < 3
                fig.marker(x, cy, color, 1.6 if coincident else 2.05)
    for x in xs:
        fig.line(x, 391, x, 394, MUTED, 0.6)
    fig.text(4, 401, "Krok k", 8.7, bold=True)
    for k in range(0, 21, 5):
        fig.text(xs[k], 401, str(k), 8.7, align="center")
    for y, key, label in ((412, "aggression_a", "Agresja"), (423, "fear_a", "Strach")):
        fig.text(4, y, label, 8.7, bold=True)
        for k in range(0, 21, 5):
            fig.text(xs[k], y, number(data[k][key], 2), 8.7, align="center")
    fig.line(4, 434, WIDTH - 4, 434)
    fig.text(4, 444, "Zwycięstwa bandy dynamicznej: punkty to wyniki kroków, linia to średnia ruchoma z 3 kroków (k = 1–19).",
             8.25, MUTED)
    return fig


def performance(series, offset):
    suffix = "z przesunięciem fazowym" if offset else "bez przesunięcia fazowego"
    fig = Figure("Planowanie " + suffix, "8 akcji   |   7 celów", 252)
    color = BLUE if offset else RUST
    fig.marker(9, 34, color, 2)
    fig.text(17, 34, "Pojedynczy pomiar", 8.7)
    fig.line(148, 34, 168, 34, INK, 1.4)
    fig.marker(158, 34, INK, 3, True)
    fig.text(176, 34, "Średnia z 20 powtórzeń", 8.7)
    fig.path([(323, 34), (345, 34)], MUTED, 1, dashed=True)
    fig.text(351, 34, "Próg 60 FPS", 8.7)
    labels = [("Średni czas", "na wywołanie", "[ms]"),
              ("Maks. czas", "na takt fizyki", "[ms]"),
              ("Płynność", "[FPS]")]
    xs = [119 + (a - 1) * 11.5 for a in AGENTS]
    for metric, label, top in zip(PERFORMANCE, labels, (49, 108, 167)):
        maximum = ceiling(max(r[metric] for group in series.values() for r in group.values()))
        maximum = max(maximum, 60) if metric == "fps" else maximum
        y = fig.axis(label, top, 42, maximum, [100, *xs, 414])
        if metric == "fps":
            fig.path([(100, y(60)), (414, y(60))], MUTED, 1, dashed=True)
        fig.line(100, top + 50, 414, top + 50, "EFF4F7", 11.5)
        fig.text(4, top + 50, "Średnia", 8.5, MUTED)
        centres = []
        for x, agents in zip(xs, AGENTS):
            values = [series[offset, agents][trial][metric] for trial in range(1, 21)]
            mean = fmean(values)
            centres.append((x, y(mean)))
            fig.text(x, top + 50, number(mean, 1 if metric == "fps" else 3), 8.5, bold=True, align="center")
            # Spread repeated measurements only horizontally, not on the value axis.
            for i, value in enumerate(values):
                fig.marker(x + ((7 * i) % 20 - 9.5) * 1.3, y(value), color, 1.6)
        fig.path(centres, INK, 1.3)
        for x, cy in centres:
            fig.marker(x, cy, INK, 3.3, True)
    for agents, x in zip(AGENTS, xs):
        fig.text(x, 231, str(agents), 8.8, align="center")
    fig.text((xs[0] + xs[-1]) / 2, 244, "Liczba aktywnych agentów", 9, bold=True, align="center")
    return fig


def variance_figure(summary):
    data = [summary["sensitivity", k] for k in range(21)]
    fig = Figure("Wyniki i wariancje dla bandy dynamicznej", "21 kroków po 5 starć", 311)
    # The indicator's variance is in 0/1 units, not in squared percentage points.
    panels = [
        ("Zwycięstwa [%]", "win_pct_a", 100, 5),
        ("Wariancja wskaźnika wygranej (0/1)", "win_indicator_var_a", 0.3, 3),
        ("Średni czas do zwycięstwa [s]", "mean_win_s_a", 60, 3),
        ("Wariancja czasu do zwycięstwa [s²]", "win_time_var_s2_a", None, 2),
        ("Średnia liczba poległych", "mean_losses_a", 6, 3),
        ("Wariancja liczby poległych", "losses_var_a", None, 2)]
    for index, (title, key, upper, parts) in enumerate(panels):
        row, col = divmod(index, 2)
        top = (48, 123, 198)[row]
        xs = [(32, 247)[col] + k * 8.5 for k in range(21)]
        values = [d[key] for d in data]
        if upper is None:
            upper = ceiling(max((v for v in values if v is not None), default=0))
        color = INK if col else BLUE
        fig.text(xs[10], top - 13, title, 8.9, color, bold=True, align="center")
        y = fig.axis((), top, 48, upper, xs[::5], parts=parts)
        previous = None
        for x, value in zip(xs, values):
            if value is None:
                previous = None  # Do not bridge a step with an undefined statistic.
                continue
            point = (x, y(value))
            if previous:
                fig.path([previous, point], color, 1, dashed=bool(col))
            previous = point
        for x, value in zip(xs, values):
            if value is not None:
                fig.marker(x, y(value), color, 2.1 if col else 2.0, diamond=bool(col))
        if row == 2:
            fig.text(xs[0] - 8, 258, "Krok", 8.3, MUTED, align="right")
            for k in range(0, 21, 5):
                fig.text(xs[k], 258, str(k), 8.5, align="center")
    fig.line(4, 269, WIDTH - 4, 269)
    fig.text(4, 279, "Wskaźnik wygranej: 1 za zwycięstwo, 0 za każdy inny wynik. Straty obejmują wszystkie starcia.",
             8.25, MUTED)
    counts = [d["wins_a"] for d in data]
    if min(counts) >= 2:
        n = str(min(counts)) if min(counts) == max(counts) else f"{min(counts)}–{max(counts)}"
        note = f"Czas dotyczy tylko wygranych (n = {n} na krok). Dla wskaźnika wygranej i liczby poległych n = 5."
        caveat = "Wariancje z próby mają dzielnik n − 1. Przy niewielu obserwacjach oszacowania są mało precyzyjne."
    else:
        note = "Czas dotyczy tylko wygranych. Bez zwycięstw nie ma średniej, a przy mniej niż dwóch nie ma"
        caveat = "wariancji czasu. Wariancje z próby mają dzielnik n − 1. Brak punktu nie oznacza zera."
    fig.text(4, 291, note, 8.25, MUTED)
    fig.text(4, 303, caveat, 8.25, MUTED)
    return fig


def cpu_profile(ticks, windows):
    """Wall time on x. Vertical strokes are individual ticks, steps are process windows."""
    fig = Figure("Obciążenie procesora w czasie", "Próba 1   |   130 taktów fizyki", 401)
    duration = math.ceil(max(group[-1]["window_end_ms"] for group in windows.values()) / 100) / 10
    process_max = ceiling(max(w["process_cpu_pct"] for group in windows.values() for w in group))
    for agents, top, label in ((5, 51, "A    5 agentów"), (25, 222, "B    25 agentów")):
        max_ms = ceiling(max(t["planning_cpu_ms"] for offset in (0, 1)
                             for t in ticks[offset, agents]))
        fig.text(4, top - 16, label, 9.5, bold=True)
        for offset, start, color, heading in ((1, 84, BLUE, "Z przesunięciem"),
                                               (0, 267, RUST, "Bez przesunięcia")):
            key = offset, agents
            end = start + 150
            mid = (start + end) / 2
            fig.text(mid, top - 16, heading, 9.3, color, bold=True, align="center")

            def x(ms):
                return start + (end - start) * ms / (1000 * duration)

            labels = list(range(0, int(duration * 1000) + 1, 500))
            grid = sorted(set([x(ms) for ms in labels] + [end]))
            y = fig.axis(("CPU planera", "[ms / takt]") if offset else (), top, 47, max_ms, grid)
            for t in ticks[key]:
                if t["planning_cpu_ms"]:
                    tx = x(t["time_ms"])
                    fig.line(tx, y(0), tx, y(t["planning_cpu_ms"]), color, 0.93)
            peak = max(t["planning_cpu_ms"] for t in ticks[key])
            fig.text(mid, top + 57, "Maksimum: " + number(peak, 3) + " ms",
                     8.4, color, bold=True, align="center")
            y = fig.axis(("CPU procesu", "[%]") if offset else (), top + 69, 50, process_max, grid,
                         parts=min(5, max(2, math.ceil(process_max / 50))))
            steps = []
            for window in windows[key]:
                level = y(window["process_cpu_pct"])
                steps.extend([(x(window["window_start_ms"]), level),
                              (x(window["window_end_ms"]), level)])
            fig.path(steps, color, 1.2)
            for ms in labels:
                fig.text(x(ms), top + 131, number(ms / 1000), 8.3, MUTED, align="center")
    fig.line(4, 194, WIDTH - 4, 194)
    fig.text(WIDTH / 2, 367, "Czas od początku pomiaru [s]", 9.2, bold=True, align="center")
    fig.line(4, 375, WIDTH - 4, 375)
    fig.text(4, 383, "Kreski: łączny czas CPU planera w takcie. Linia schodkowa: obciążenie całego procesu gry",
             8.3, MUTED)
    fig.text(4, 394, "w oknach co najmniej 50 ms, łącznie z renderowaniem. 100% oznacza jeden procesor logiczny.",
             8.3, MUTED)
    return fig


def generate(source, destination, only=None, check=False):
    """Check all requested inputs and render to staging before replacing any output."""
    if not check:
        destination.mkdir(parents=True, exist_ok=True)
    with TemporaryDirectory(dir=None if check else destination) as folder:
        stage = Path(folder)
        if only != "performance":
            summary = read_battles(source / "battles.csv")
            write_summary(stage / "summary.csv", summary)
            for case in ("bravery", "loyalty"):
                comparison(summary[case, 0]).save(stage, "exp_" + case)
            sensitivity(summary).save(stage, "exp_sensitivity")
            variance_figure(summary).save(stage, "exp_variance")
        if only != "battles":
            series = read_performance(source / "performance.csv")
            cpu_profile(*read_cpu(source)).save(stage, "profil_cpu")
            for offset, suffix in ((1, ""), (0, "_no_offset")):
                performance(series, offset).save(stage, "wykres_wydajnosci" + suffix)
        stale = []
        for path in sorted(stage.iterdir()):
            subdir = "experiments" if path.suffix == ".csv" else "thesis/images"
            target = destination / subdir / path.name
            if check:
                if not target.is_file() or path.read_bytes() != target.read_bytes():
                    stale.append(str(target))
                else:
                    print("OK", target)
            else:
                target.parent.mkdir(parents=True, exist_ok=True)
                path.replace(target)
                print(target)
        if stale:
            raise SystemExit("Missing or different output:\n" + "\n".join(stale))


if __name__ == "__main__":
    root = Path(__file__).resolve().parent
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--source", type=Path, default=root, help="directory with the raw CSV files")
    parser.add_argument("--destination", type=Path, default=root.parent, help="documentation directory")
    parser.add_argument("--only", choices=("battles", "performance"))
    parser.add_argument("--check", action="store_true", help="compare regenerated files without replacing them")
    args = parser.parse_args()
    generate(args.source, args.destination, args.only, args.check)
