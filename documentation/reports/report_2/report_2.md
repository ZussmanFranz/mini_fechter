# Scrum: Backlog produktu

## 1. O projekcie i produkcie

### Nazwa projektu

Implementacja algorytmu Goal Oriented Action Planning

### Adresowany problem

Porównanie algorytmów sterowania postaci w grach komputerowych.

### Obszar zastosowania

Gry komputerowe.

### Cel i zakres projektu

Celem pracy jest analiza algorytmów sterowania zachowaniem postaci w grach komputerowych, ze szczególnym uwzględnieniem metody Goal Oriented Action Planning (GOAP). Praca obejmuje również porównanie GOAP z dwoma szeroko stosowanymi podejściami: Behavior Tree oraz Finite State Machine, ze wskazaniem ich zalet, ograniczeń i obszarów zastosowań. Dodatkowo w ramach pracy zostanie przygotowany praktyczny przykład implementacji GOAP w prostej grze 2D.

Cele projektu:

1) Przegląd literatury oraz omówienie zasad działania GOAP, Behavior Trees i Finite State Machines.
2) Analiza porównawcza algorytmów pod kątem struktury, elastyczności, łatwości rozbudowy i zastosowań w grach.
3) Zaprojektowanie i implementacja przykładowego systemu GOAP w autorskiej grze 2D.

Szczegółowe aspekty implementacji samej gry autorskiej wykraczają poza zakres projektu, dlatego uwzględnione zostaną wyłącznie elementy bezpośrednio związane z implementacją algorytmu GOAP.

### Główne etapy projektu

1) Przegląd literatury oraz omówienie zasad działania GOAP, Behavior Trees i Finite State Machines.
2) Analiza porównawcza algorytmów pod kątem struktury, elastyczności, łatwości rozbudowy i zastosowań w grach.
3) Zaprojektowanie systemu GOAP w autorskiej grze 2D.
4) Implementacja systemu GOAP.

## 2. Persony użytkowników

1) Tomek - tworzy gry o systemowej rozgrywce polegające na naturalnym i wiarygodnym zachowaniu postaci, wykorzystując Godot i chcę się nauczyć tworzenia systemów opartych o GOAP, ale nie jest pewny, czy ten algorytm będzie najlepszym rozwiązaniem i w jaki sposób ma go stworzyć.

## 3. Scenariusz użycia produktu

1) Tomek stoi przed problemem wyboru odpowiedniego algorytmu do implementacji sztucznej inteligencji (AI) w swojej grze. Po krótkich poszukiwaniach w Internecie natrafia na opracowany przez nas projekt. Na wstępie zapoznaje się z **wprowadzeniem zawierającym porównanie najpopularniejszych algorytmów sztucznej inteligencji stosowanych w grach: GOAP, Behaviour Tree oraz Finite State Machine**. Użytkownik uświadamia sobie, że nie ma jednego, uniwersalnego rozwiązania i przystępuje do analizy wymagań własnego projektu. Zgodnie z założeniami projektowymi Tomka, sztuczna inteligencja w jego grze musi realizować złożone modele zachowań, przetwarzać wiele czynników jednocześnie (np. głód, poziom zdrowia, strach) oraz konstruować skomplikowane plany wymagające sekwencyjnego wykonania szeregu akcji. Na podstawie przeprowadzonego porównania trzech algorytmów, Tomek dochodzi do wniosku, że w specyfice jego projektu zastosowanie zaawansowanego algorytmu GOAP będzie w pełni uzasadnione.
2) Po dokonaniu wyboru algorytmu Tomek przechodzi do etapu jego projektowania i implementacji, jednak brakuje mu odpowiedniej wiedzy technicznej, aby zrealizować to samodzielnie. Zauważa, że udostępnione repozytorium zawiera **otwarty i przejrzyście zorganizowany projekt w silniku Godot**, który demonstruje **implementację algorytmu GOAP na przykładzie prostej gry 2D**. Stanowi to bezpośrednią odpowiedź na jego potrzeby projektowe. Użytkownik zyskuje dostęp do czytelnej, **interaktywnej dokumentacji projektu** oraz do **trybu deweloperskiego, który umożliwia śledzenie zachowania wybranej postaci w czasie trwania rozgrywki**. Wykorzystując elastyczny system obiektów silnika Godot, Tomek ma możliwość **bezpośredniej modyfikacji wartości poszczególnych parametrów oraz analizy wynikających z nich zmian w zachowaniu postaci**.

## 4. Backlog produktu

![Aktualny backlog produktu.](./Backlog.png)

Powyższy obraz przedstawia aktualny stan backlogu produktu. Każdemu elementowi przypisano etykietę z priorytetem w formacie „Priority [x]” (gdzie x oznacza wartość priorytetu). Zastosowano skalę odwrotną: im niższa wartość liczbowa priorytetu, tym większy jest wpływ danego elementu na poziom zadowolenia interesariuszy.

Każdy element posiada również unikalny identyfikator umieszczony na początku nazwy (w formacie „#[x]”). Identyfikatory nadawane są chronologicznie, zgodnie z kolejnością dodawania zadań do listy. Elementy w backlogu zostały posortowane według kolejności realizacji - pozycje znajdujące się wyżej na liście mają wyższy priorytet wykonania.

## 5. Kryteria akceptacji

### Wybranych elementów

![Kryteria akceptacji #1](./Kryteria_1.png)
Kryteria akceptacji elementu #1.

![Kryteria akceptacji #3](./Kryteria_3.png)
Kryteria akceptacji elementu #3.

![Kryteria akceptacji #4](./Kryteria_4.png)
Kryteria akceptacji elementu #4.

![Kryteria akceptacji #6](./Kryteria_6.png)
Kryteria akceptacji elementu #6.

### Całego produktu

Projekt zostanie uznany za ukończony, gdy spełnione zostaną kryteria akceptacji dla wszystkich elementów o priorytecie 1 oraz 2.

## 6. Definicja ukończenia

Element backlogu produktu jest ukończony gdy:

1) Napisano kod (bądź dokument w przypadku elementów nie programistycznych).
1) Zmiany umieszczono w repozytorium na dedykowanej gałęzi roboczej i utworzono dla nich Pull Request.
1) Kod (bądź dokument) został sprawdzony i zatwierdzony przez wszystkich członków zespołu.
1) Po zatwierdzeniu zmian Pull Request został pomyślnie scalony (merge) z główną gałęzią repozytorium.
1) Zaktualizowano stan zadania w backlogu produktu.
