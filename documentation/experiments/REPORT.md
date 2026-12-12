# Od pomiarów do rozdziałów 6 i 7

Wyniki w rozdziale 6 pochodzą z renderowanego testu obciążenia, a w rozdziale 7
z osobnych symulacji bez renderowania. Nie należy mieszać FPS z pierwszego testu
z czasem gry mierzonym w drugim.

| Dane w tym katalogu | Zastosowanie |
|---|---|
| `performance_trace.jsonl` | Metadane, pełne przedziały między klatkami i wywołania planera w każdej próbie |
| `performance.csv`, `performance_summary.csv` | 160 prób, 8 konfiguracji, dwa wykresy i dwie tabele wydajności |
| `battles.csv`, `battles_starts.csv` | 305 wyników, ziarna i pozycje początkowe obu stron |
| `summary.csv` | Dwa porównania i 21 punktów analizy wrażliwości, wyliczone z `battles.csv` |

Przebieg i ograniczenia obu doświadczeń opisują [PERFORMANCE.md](PERFORMANCE.md)
oraz [BATTLES.md](BATTLES.md). Zasady agregacji i generowania ilustracji
podano w [PLOTS.md](PLOTS.md).

## Kontrola i skład

Z katalogu głównego repozytorium uruchom kolejno kontrolę zapisu pomiarów,
zgodności wykresów i aktualności tabel. Po pozytywnym wyniku złóż pracę:

```sh
python3 -B mini-fechter/experiments/performance/analyze.py documentation/experiments --check
python3 -B documentation/experiments/plot_results.py --check
python3 -B documentation/experiments/check_tables.py
cd documentation/thesis
latexmk -norc -lualatex -no-shell-escape -halt-on-error -file-line-error -interaction=nonstopmode PracaMagisterka.tex
```

Skrypt `check_tables.py` korzysta wyłącznie z biblioteki standardowej Pythona 3. Porównuje
wiersze pięciu tabel z wynikami po zaokrągleniu. Średnie w rozdziale 6 liczy
z pomiarów pojedynczych prób; P95 bierze z podsumowania połączonych klatek.
W rozdziale 7 czyta wyniki poszczególnych starć, niezależnie od agregacji
w skrypcie wykresów. Sprawdza też kompletność numerów prób. Nie porównuje
interpretacji zapisanych w tekście ani zawartości grafiki.

Dla całej procedury użyj Pythona 3.10+ z Pycairo i czcionki Arial (szczegóły
w [PLOTS.md](PLOTS.md)). Do składu potrzeba LuaLaTeX, Biber, latexmk i pakietów używanych przez
`Szablon.cls`. Fonty dołączono w `documentation/thesis/fonts/`. Wynikiem jest
`documentation/thesis/PracaMagisterka.pdf`. W składzie używane są wektorowe
pliki PDF o szerokości 150 mm z katalogu `images/`. Wersje PNG służą do podglądu.

## Po ponownym pomiarze

1. Zachowaj pierwotne pliki. Nową serię zapisz w oddzielnym katalogu. Zastępuj
   dane dopiero po weryfikacji kompletnego przebiegu, nie po próbach technicznych.
2. Przelicz podsumowania i wykresy z tej samej serii. Z katalogu głównego uruchom
   `python3 -B documentation/experiments/plot_results.py` (wymaga Pycairo).
3. Polecenie `python3 -B documentation/experiments/check_tables.py --print-rows`
   wypisze treść wierszy LaTeX z etykietą każdej tabeli. Nie nadpisuje dokumentu.
   Zachowaj nagłówki, zaktualizuj wiersze i sprawdź wnioski, w tym ocenę WN2.
4. Uruchom kontrolę i skład powyżej. W PDF sprawdź kolejność tabel, czytelność
   legend, przecinki dziesiętne, opisy osi i odwołania. Nie zakładaj, że
   zmiana wyników w CSV sama zmieni tekst pracy.
