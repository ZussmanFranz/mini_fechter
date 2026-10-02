# Regulamin kompilacji pracy dyplomowej.
#
# Uruchomienie:   latexmk PracaMagisterka.tex
# Czyszczenie:    latexmk -C
#
# UWAGA: polecenie należy wywoływać z katalogu documentation/thesis - latexmk
# wczytuje ten plik konfiguracyjny z bieżącego katalogu roboczego.
#
# latexmk sam wykonuje pełny cykl lualatex -> biber -> lualatex x2, dzięki czemu
# odwołania \cite drukują się jako numery [1], [2], a nie jako nazwy kluczy.

$pdf_mode = 4;    # lualatex (wymagany przez Szablon.cls i czcionki Arial)
$postscript_mode = 0;
$dvi_mode = 0;

$lualatex = 'lualatex -interaction=nonstopmode -file-line-error -synctex=1 %O %S';

$bibtex_use = 2;  # uruchamiaj biber i czyść pliki pomocnicze bibliografii
$biber = 'biber --validate-datamodel %O %S';

# Pliki pomocnicze usuwane przez `latexmk -c` / `-C`
$clean_ext = 'bbl bcf run.xml synctex.gz lof lot loa out';
