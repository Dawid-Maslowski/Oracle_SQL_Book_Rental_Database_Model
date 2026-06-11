# Wypożyczalnia Książek — Relacyjna Baza Danych Oracle

Projekt akademicki: kompletna baza danych wypożyczalni książek zbudowana w Oracle Database z wykorzystaniem SQL i PL/SQL.

## Opis projektu

System zarządza wypożyczalnią książek — od katalogu tytułów i autorów, przez rejestrację klientów i pracowników, po obsługę wypożyczeń, zwrotów, rezerwacji, płatności i kar za zwłokę. Baza zawiera 11 tabel, 8 widoków (w tym zmaterializowany), 2 pakiety PL/SQL i 6 wyzwalaczy.

## Schemat ERD

![ERD](erd_wypozyczalnia.pdf)

Diagram w pliku `erd_wypozyczalnia.pdf` / `erd_wypozyczalnia.mermaid`.

### Tabele

| Tabela | Opis | Rekordy |
|---|---|---|
| `KATEGORIE` | Słownik gatunków książek | 8 |
| `AUTORZY` | Pisarze i tłumacze | 28 |
| `PRODUKTY` | Tytuły książek (ISBN, stawka dzienna) | 25 |
| `PRODUKTY_AUTORZY` | Relacja M:N produkt ↔ autor (klucz złożony) | 30 |
| `EGZEMPLARZE` | Fizyczne sztuki książek (status, sygnatura) | 62 |
| `KLIENCI` | Zarejestrowani użytkownicy | 20 |
| `PRACOWNICY` | Obsługa wypożyczalni | 4 |
| `WYPOZYCZENIA` | Centralna tabela operacyjna | 42 |
| `PLATNOSCI` | Opłaty za wypożyczenie i kary za zwłokę | 35 |
| `REZERWACJE` | Rezerwacje tytułów przez klientów | 8 |
| `LOG_AUDYT` | Uniwersalna tabela audytowa | 25+ |

### Kluczowe relacje

- `KATEGORIE → PRODUKTY → EGZEMPLARZE → WYPOZYCZENIA` — łańcuch kluczy obcych
- `PRODUKTY ↔ AUTORZY` — relacja wiele-do-wielu przez tabelę łączącą `PRODUKTY_AUTORZY`
- `WYPOZYCZENIA` — trzy klucze obce (klient, egzemplarz, pracownik)
- `LOG_AUDYT` — bez FK, uniwersalna tabela audytowa wypełniana przez wyzwalacze

## Struktura plików

```
01_ddl.sql          — DDL: tabele, sekwencje, więzy integralności, indeksy
02_dml.sql          — DML: dane testowe (realistyczna migawka biblioteki)
03_views.sql        — Widoki raportowe + widok zmaterializowany
04_packages.sql     — Pakiety PL/SQL (logika biznesowa + raporty)
05_triggers.sql     — Wyzwalacze (audyt, walidacja, blokady)
erd_wypozyczalnia.pdf       — Diagram ERD
erd_wypozyczalnia.mermaid   — Diagram ERD (źródło Mermaid)
```

## Uruchomienie

### Wymagania

- Oracle Database 12c+ (testowane na Oracle XE 21c)
- SQL Developer lub SQL*Plus

### Instalacja

Uruchom skrypty **w kolejności numerycznej** (F5 w SQL Developer):

```sql
@01_ddl.sql
@02_dml.sql
@03_views.sql
@04_packages.sql
@05_triggers.sql
```

Każdy skrypt jest idempotentny — można uruchamiać wielokrotnie. Przy ponownym ładowaniu danych po utworzeniu triggerów należy chwilowo wyłączyć wyzwalacze walidacyjne:

```sql
ALTER TRIGGER trg_wypoz_before_insert DISABLE;
ALTER TRIGGER trg_rezerwacja_walidacja DISABLE;
@02_dml.sql
ALTER TRIGGER trg_wypoz_before_insert ENABLE;
ALTER TRIGGER trg_rezerwacja_walidacja ENABLE;
```

## Funkcjonalności

### DDL (`01_ddl.sql`)

- 11 tabel z nazwanymi więzami integralności (PK, FK, UNIQUE, CHECK, NOT NULL)
- 10 sekwencji z `DEFAULT NEXTVAL` (Oracle 12c+)
- 11 indeksów dodatkowych (na FK + indeksy biznesowe)
- Komentarze na tabelach i kolumnach (`COMMENT ON`)

### DML (`02_dml.sql`)

- Realistyczne dane: polscy autorzy, prawdziwe tytuły, ISBN-y
- Daty względne (`SYSDATE ± N`) — dane zawsze aktualne
- Spójna migawka: 20 aktywnych wypożyczeń, 22 historyczne, 5 przeterminowanych
- Relacja M:N w akcji: tłumacze + autorzy przy jednym tytule

### Widoki (`03_views.sql`)

- `V_KATALOG` — pełny katalog z LISTAGG (autorzy sklejeni w jeden string)
- `V_DOSTEPNOSC` — pivot statusów egzemplarzy przez CASE+SUM
- `V_AKTYWNE_WYPOZYCZENIA` — kolumny wyliczane (dni zwłoki, szacowana kara, alert)
- `V_ZALEGLOSCI` — widok na widoku
- `V_HISTORIA_KLIENTA` — historia per klient z wielopoziomowym CASE
- `V_PLATNOSCI_NIEZAPLACONE` — lista dłużników
- `V_STATYSTYKI_PRODUKTOW` — agregaty (COUNT, SUM, AVG, ROUND, NVL)
- `MV_PODSUMOWANIE_KATEGORII` — widok zmaterializowany (REFRESH ON DEMAND)

### Pakiety PL/SQL (`04_packages.sql`)

**PKG_WYPOZYCZALNIA** — logika biznesowa:
- Stałe publiczne, typ rekordowy, wyjątki użytkownika
- `oblicz_kare()` — funkcja licząca karę za zwłokę
- `sprawdz_dostepnosc()` — funkcja sprawdzająca dostępność
- `pobierz_info_klienta()` — procedura z parametrem OUT (typ rekordowy)
- `wypozycz_egzemplarz()` — pełna transakcja (walidacja → INSERT → UPDATE → COMMIT/ROLLBACK)
- `zwroc_egzemplarz()` — obsługa zwrotu z automatyczną karą
- `nalicz_kary_zaleglosci()` — kursor jawny (OPEN/FETCH/CLOSE/%NOTFOUND/%ROWCOUNT)
- `loguj_operacje()` — procedura prywatna (widoczna tylko w ciele pakietu)

**PKG_RAPORTY** — raporty:
- `raport_zaleglosci` — kursor jawny z FETCH/CLOSE
- `raport_klienta()` — kursor FOR z parametrem, komunikacja między pakietami
- `raport_popularnosci()` — kursor z parametrem (top N)
- `raport_finansowy` — kursory niejawne, SQL%ROWCOUNT

### Wyzwalacze (`05_triggers.sql`)

- `TRG_EGZ_STATUS_AUDYT` — AFTER UPDATE OF, WHEN, :OLD/:NEW → LOG_AUDYT
- `TRG_KLIENT_STATUS_AUDYT` — AFTER UPDATE OF → LOG_AUDYT + DBMS_OUTPUT
- `TRG_REZERWACJA_STATUS_AUDYT` — AFTER UPDATE OF → LOG_AUDYT
- `TRG_WYPOZ_BEFORE_INSERT` — BEFORE INSERT, walidacja klienta i egzemplarza
- `TRG_REZERWACJA_WALIDACJA` — BEFORE INSERT, blokada duplikatów
- `TRG_WYPOZ_BLOKUJ_DELETE` — BEFORE DELETE, ochrona aktywnych wypożyczeń

## Przykłady użycia

```sql
-- Sprawdź dostępność Wiedźmina
SELECT pkg_wypozyczalnia.sprawdz_dostepnosc(2) FROM dual;

-- Wypożycz książkę
DECLARE v_id NUMBER;
BEGIN
    pkg_wypozyczalnia.wypozycz_egzemplarz(
        p_klient_id => 1, p_egzemplarz_id => 4,
        p_pracownik_id => 3, p_dni => 14, p_wypoz_id => v_id);
END;
/

-- Raport zaległości
EXEC pkg_raporty.raport_zaleglosci;

-- Top 5 najpopularniejszych tytułów
EXEC pkg_raporty.raport_popularnosci(5);
```

## Technologie

- Oracle Database (SQL, PL/SQL)
- Oracle SQL Developer
- Mermaid (diagramy ERD)

## Autor

Projekt akademicki.
