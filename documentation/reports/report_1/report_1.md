# Organizacja i infrastruktura projektu

## 1. Opis projektu i produktu

### Nazwa projektu

Implementacja algorytmu Goal Oriented Action Planning

### Adresowany problem

Porównanie algorytmów sterowania postaci w grach komputerowych.

### Obszar zastosowania

Gry komputerowe.

### Interesariusze, użytkownicy i ich potrzeby

Szczegóły w punkcie "2. Interesariusze i użytkownicy".

### Cel i zakres projektu

Celem pracy jest analiza algorytmów sterowania zachowaniem postaci w grach komputerowych, ze szczególnym uwzględnieniem metody Goal Oriented Action Planning (GOAP). Praca obejmuje również porównanie GOAP z dwoma szeroko stosowanymi podejściami: Behavior Tree oraz Finite State Machine, ze wskazaniem ich zalet, ograniczeń i obszarów zastosowań. Dodatkowo w ramach pracy zostanie przygotowany praktyczny przykład implementacji GOAP w prostej grze 2D.

Cele projektu:

1) Przegląd literatury oraz omówienie zasad działania GOAP, Behavior Trees i Finite State Machines.
2) Analiza porównawcza algorytmów pod kątem struktury, elastyczności, łatwości rozbudowy i zastosowań w grach.
3) Zaprojektowanie i implementacja przykładowego systemu GOAP w autorskiej grze 2D.

Szczegółowe aspekty implementacji samej gry autorskiej wykraczają poza zakres projektu, dlatego uwzględnione zostaną wyłącznie elementy bezpośrednio związane z implementacją algorytmu GOAP.

### Inne współpracujące systemy

Godot - silnik do tworzenia gier komputerowych.

### Termin

Styczeń 2027.

### Główne etapy projektu

1) Przegląd literatury oraz omówienie zasad działania GOAP, Behavior Trees i Finite State Machines.
2) Analiza porównawcza algorytmów pod kątem struktury, elastyczności, łatwości rozbudowy i zastosowań w grach.
3) Zaprojektowanie systemu GOAP w autorskiej grze 2D.
4) Implementacja systemu GOAP.

## 2. Interesariusze i użytkownicy

Interesariuszami są twórcy gier niezależnych oraz opiekun projektu.

Użytkownikami końcowymi są zarówno interesariusze, jak i sami twórcy projektu. Interesariusze otrzymają porównanie głównych algorytmów sterowania postaciami dostępnych na rynku oraz przykładową implementację GOAP. Natomiast twórcy projektu poszerzą swoją wiedzę w zakresie adresowanego problemu oraz stworzą podstawy gry, którą będzie można w przyszłości rozbudowywać.

## 3. Zespół

1) Yauheni Pyryeu 201253.
2) Matsvei Kasparovich 201627.

Ze względu na ścisłą specyfikę tematu oraz małą liczbę członków zespołu, przypisane role i zadania do wykonania są do siebie bardzo zbliżone.

Yauheni Pyryeu pełni rolę kierownika projektu, co wiąże się z większym zaangażowaniem w prace organizacyjne, rozwój koncepcji oraz tworzenie dokumentacji. Natomiast w kwestii projektowania architektury oraz pisania kodu podział obowiązków jest równomierny.

Po wdrożeniu każdej nowej funkcjonalności przeprowadzana jest wewnętrzna procedura kontroli jakości. Z kolei podczas każdego spotkania z opiekunem realizowana jest zewnętrzna kontrola jakości.

## 4. Komunikacja w zespole i z interesariuszami

Komunikacja pomiędzy członkami zespołu odbywa się asynchronicznie przy użyciu grupy w aplikacji Telegram oraz synchronicznie (w zależności od potrzeb) za pośrednictwem platformy Discord.

Komunikacja zespołu z opiekunem projektu odbywa się drogą mailową (Outlook) oraz poprzez zdalne spotkania na platformie Discord. Spotkania te mają miejsce co najmniej raz w miesiącu.

## 5. Współdzielenie dokumentów i kodu

Dokumenty oraz kod źródłowy są przechowywane w repozytorium GitHub (repozytorium pozostaje prywatne na czas trwania prac nad projektem, natomiast po ich zakończeniu zostanie upublicznione).

Osobą odpowiedzialną za konfigurację i utrzymanie repozytorium, a także za porządek w dokumentacji, jest Yauheni Pyryeu.

Raporty są nazywane w następujący sposób: **report_X.pdf**, gdzie X oznacza numer bieżącego raportu (przykładowo, niniejszy dokument nosi nazwę report_1.pdf). Każdy dokument PDF ma swój edytowalny odpowiednik w formacie Markdown.

## 6. Narzędzia

* **GitHub** – przechowywanie oraz wersjonowanie kodu i dokumentacji.
* **Miro** – wspólna przestrzeń do tworzenia diagramów i schematów wizualnych.
* **Godot** – silnik służący do implementacji gry autorskiej, pozwalający również na edycję kodu.
* **Visual Studio Code** – edytor wykorzystywany do pracy z kodem oraz dokumentami niezwiązanymi bezpośrednio z projektem w silniku Godot.
* **Krita, Photoshop** – aplikacje graficzne do tworzenia zasobów gry (ang. game assets).
