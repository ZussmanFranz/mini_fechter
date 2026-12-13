# Przekazanie danych do dokumentacji

Wyniki w rozdziale 6 pochodzą z renderowanego testu obciążenia, a w rozdziale 7
z osobnych symulacji bez renderowania. Nie należy mieszać FPS z pierwszego testu
z czasem gry mierzonym w drugim.

| Dane w tym katalogu | Zastosowanie |
|---|---|
| `performance_trace.jsonl` | Metadane, pełne przedziały między klatkami i wywołania planera w każdej próbie |
| `performance.csv`, `performance_summary.csv` | 160 prób, 8 konfiguracji, dwa wykresy i dwie tabele wydajności |
| `performance_cpu_trace.jsonl`, `performance_timeline.csv`, `performance_process_cpu.csv` | 4 oddzielne przebiegi z pomiarem czasu CPU głównego wątku i całego procesu |
| `battles.csv`, `battles_starts.csv` | 305 wyników, ziarna, pozycje startowe, przydział eskorty i kapitanów |
| `summary.csv` | Dwa porównania i 21 punktów analizy wrażliwości, wyliczone z `battles.csv` |

Przebieg i ograniczenia obu doświadczeń opisują [PERFORMANCE.md](PERFORMANCE.md)
oraz [BATTLES.md](BATTLES.md). Zasady agregacji i generowania ilustracji
podano w [PLOTS.md](PLOTS.md).

## Gdzie szukać wyników

| Badanie | Tabele | Rysunki |
|---|---|---|
| Karta 63. Planowanie z przesunięciem | 6.4 | 6.1 i lewe kolumny 6.3 |
| Karta 64. Planowanie bez przesunięcia | 6.5 | 6.2 i prawe kolumny 6.3 |
| Karta 65. Odważna (A) i tchórzliwa (B) | 7.2 | 7.1 |
| Karta 66. Lojalna (A) i nieposłuszna (B) | 7.3 | 7.2 |
| Karta 70. Zmienna agresja i strach (A) wobec profilu kontrolnego (B) | 7.4 i 7.5 | 7.3 i 7.4 |

Profil CPU porównuje wyłącznie wybrane przebiegi dla pięciu i 25 agentów,
nie zastępuje testu 160 prób. Dla karty 70 badano punkt początkowy i 20 kolejnych
kroków. W każdym punkcie jest pięć walk. Wariancje z próby podano dla
wskaźnika wygranej A (0 lub 1), liczby poległych w A (0–6) i czasu do wygranej
A w sekundach. Tylko ostatnia miara obejmuje wyłącznie wygrane. Brak wygranych
oznacza brak średniego czasu zwycięstwa, a mniej niż dwie wygrane oznaczają
brak jego wariancji. Kreski w tabelach i puste pola w CSV nie oznaczają zera.

## Kontrola i skład

Z katalogu głównego repozytorium uruchom kolejno kontrolę zapisu pomiarów,
zgodności wykresów i aktualności tabel. Po pozytywnym wyniku złóż pracę:

```sh
python3 -B mini-fechter/experiments/performance/analyze.py documentation/experiments --check
python3 -B mini-fechter/experiments/performance/timeline.py documentation/experiments --check
python3 -B documentation/experiments/plot_results.py --check
python3 -B -m unittest discover -s documentation/experiments -p 'test_check_tables.py'
python3 -B documentation/experiments/check_tables.py
cd documentation/thesis
latexmk -norc -lualatex -no-shell-escape -halt-on-error -file-line-error -interaction=nonstopmode PracaMagisterka.tex
```

Skrypt `check_tables.py` korzysta wyłącznie z biblioteki standardowej Pythona 3. Porównuje
wiersze sześciu tabel z wynikami po zaokrągleniu. Średnie w rozdziale 6 liczy
z pomiarów pojedynczych prób; P95 bierze z podsumowania połączonych klatek.
W rozdziale 7 czyta wyniki poszczególnych starć, niezależnie od agregacji
w skrypcie wykresów. Sprawdza też kompletność numerów prób, zgodność
profili, naprzemienną zmianę stron, warunki zakończenia oraz zapisane
pozycje i role obu band. Nie porównuje interpretacji zapisanych w tekście
ani zawartości grafiki.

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
