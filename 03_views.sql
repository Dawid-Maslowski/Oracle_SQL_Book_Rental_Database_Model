-- =============================================================================
--  03_views.sql  -  Wypozyczalnia ksiazek
--  Widoki raportowe:
--
--    v_katalog                 - pelny katalog ksiazek z autorami (LISTAGG)
--    v_dostepnosc              - dostepnosc egzemplarzy per tytul (CASE, GROUP BY)
--    v_aktywne_wypozyczenia    - aktywne wyp. z dniami do zwrotu / dniami zwloki
--    v_zaleglosci              - tylko przeterminowane (widok na widoku)
--    v_historia_klienta        - pelna historia wyp. kazdego klienta
--    v_platnosci_niezaplacone  - niezaplacone oplaty i kary
--    v_statystyki_produktow    - ile wyp., przychody, sredni czas
--    mv_podsumowanie_kategorii - zmaterializowany widok per kategoria
-- =============================================================================

SET SERVEROUTPUT ON SIZE UNLIMITED
SET FEEDBACK OFF
SET DEFINE OFF

PROMPT
PROMPT =============================================================================
PROMPT  Wypozyczalnia ksiazek - tworzenie widokow
PROMPT =============================================================================


-- =============================================================================
--  1. CZYSZCZENIE
-- =============================================================================
PROMPT
PROMPT --- Usuwanie istniejacych widokow ---

BEGIN
    FOR v IN (SELECT object_name, object_type
                FROM user_objects
               WHERE object_type IN ('VIEW','MATERIALIZED VIEW')
                 AND object_name IN (
                     'V_KATALOG',
                     'V_DOSTEPNOSC',
                     'V_AKTYWNE_WYPOZYCZENIA',
                     'V_ZALEGLOSCI',
                     'V_HISTORIA_KLIENTA',
                     'V_PLATNOSCI_NIEZAPLACONE',
                     'V_STATYSTYKI_PRODUKTOW',
                     'MV_PODSUMOWANIE_KATEGORII'))
    LOOP
        IF v.object_type = 'MATERIALIZED VIEW' THEN
            EXECUTE IMMEDIATE 'DROP MATERIALIZED VIEW ' || v.object_name;
        ELSE
            EXECUTE IMMEDIATE 'DROP VIEW ' || v.object_name;
        END IF;
    END LOOP;
END;
/


-- =============================================================================
--  2. V_KATALOG
--     Pelny katalog ksiazek z autorami i tlumaaczami sklejonymi w jeden string.
--     Techniki: JOIN x4, GROUP BY, LISTAGG (Oracle-specific)
-- =============================================================================
PROMPT --- Tworzenie widoku: V_KATALOG ---

CREATE VIEW v_katalog AS
SELECT
    p.produkt_id,
    p.tytul,
    k.nazwa                                          AS kategoria,
    LISTAGG(
        a.imie || ' ' || a.nazwisko
        || CASE WHEN pa.rola != 'autor' THEN ' [' || pa.rola || ']' ELSE '' END,
        ', '
    ) WITHIN GROUP (ORDER BY pa.rola, a.nazwisko)   AS autorzy,
    p.rok_wydania,
    p.isbn,
    p.stawka_dzienna,
    p.opis
FROM produkty        p
JOIN kategorie       k  ON k.kategoria_id  = p.kategoria_id
JOIN produkty_autorzy pa ON pa.produkt_id  = p.produkt_id
JOIN autorzy         a  ON a.autor_id      = pa.autor_id
GROUP BY
    p.produkt_id, p.tytul, k.nazwa,
    p.rok_wydania, p.isbn, p.stawka_dzienna, p.opis;

COMMENT ON TABLE v_katalog IS
    'Pelny katalog tytulow z autorami i tlumaaczami sklejonymi przez LISTAGG';


-- =============================================================================
--  3. V_DOSTEPNOSC
--     Ile egzemplarzy ma kazdy tytul i ile z nich jest dostepnych.
--     Techniki: LEFT JOIN, CASE+SUM jako pivot, GROUP BY
-- =============================================================================
PROMPT --- Tworzenie widoku: V_DOSTEPNOSC ---

CREATE VIEW v_dostepnosc AS
SELECT
    p.produkt_id,
    p.tytul,
    k.nazwa                                                          AS kategoria,
    COUNT(e.egzemplarz_id)                                           AS egz_lacznie,
    SUM(CASE WHEN e.status = 'dostepny'    THEN 1 ELSE 0 END)       AS egz_dostepnych,
    SUM(CASE WHEN e.status = 'wypozyczony' THEN 1 ELSE 0 END)       AS egz_wypozyczonych,
    SUM(CASE WHEN e.status = 'w naprawie'  THEN 1 ELSE 0 END)       AS egz_w_naprawie,
    SUM(CASE WHEN e.status = 'wycofany'    THEN 1 ELSE 0 END)       AS egz_wycofanych,
    p.stawka_dzienna,
    CASE
        WHEN SUM(CASE WHEN e.status = 'dostepny' THEN 1 ELSE 0 END) > 0
        THEN 'TAK'
        ELSE 'NIE'
    END                                                               AS czy_dostepna
FROM produkty    p
JOIN kategorie   k ON k.kategoria_id = p.kategoria_id
LEFT JOIN egzemplarze e ON e.produkt_id = p.produkt_id
GROUP BY p.produkt_id, p.tytul, k.nazwa, p.stawka_dzienna;

COMMENT ON TABLE v_dostepnosc IS
    'Dostepnosc egzemplarzy per tytul - pivot statusow przez CASE+SUM';


-- =============================================================================
--  4. V_AKTYWNE_WYPOZYCZENIA
--     Wszystkie aktywne wypozyczenia (data_zwrotu IS NULL) z wyliczonymi
--     dniami do zwrotu (ujemna = zwloka) i szacowana kara.
--     Techniki: JOIN x5, CASE, TRUNC, obliczenia na datach
-- =============================================================================
PROMPT --- Tworzenie widoku: V_AKTYWNE_WYPOZYCZENIA ---

CREATE VIEW v_aktywne_wypozyczenia AS
SELECT
    w.wypozyczenie_id,
    kl.klient_id,
    kl.imie || ' ' || kl.nazwisko                   AS klient,
    kl.email,
    kl.telefon,
    kl.status                                        AS status_konta,
    p.produkt_id,
    p.tytul,
    e.sygnatura,
    e.stan,
    pr.pracownik_id,
    pr.imie || ' ' || pr.nazwisko                   AS pracownik,
    w.data_wypozyczenia,
    w.data_planowanego_zwrotu,
    -- liczba dni od wypozyczenia
    TRUNC(SYSDATE) - TRUNC(w.data_wypozyczenia)     AS dni_trwa,
    -- ujemna = jeszcze jest czas, dodatnia = zwloka
    TRUNC(w.data_planowanego_zwrotu) - TRUNC(SYSDATE) AS dni_do_zwrotu,
    -- dni zwloki (0 jesli w terminie)
    GREATEST(TRUNC(SYSDATE) - TRUNC(w.data_planowanego_zwrotu), 0)
                                                     AS dni_zwloki,
    -- szacowana kara wedlug stawki 0.50 PLN / dzien zwloki
    GREATEST(TRUNC(SYSDATE) - TRUNC(w.data_planowanego_zwrotu), 0) * 0.50
                                                     AS szacowana_kara,
    CASE
        WHEN TRUNC(SYSDATE) > TRUNC(w.data_planowanego_zwrotu) THEN 'PRZETERMINOWANE'
        WHEN TRUNC(SYSDATE) = TRUNC(w.data_planowanego_zwrotu) THEN 'OSTATNI DZIEN'
        WHEN TRUNC(w.data_planowanego_zwrotu) - TRUNC(SYSDATE) <= 3 THEN 'KONCZY SIE'
        ELSE 'W TERMINIE'
    END                                              AS alert
FROM wypozyczenia w
JOIN klienci     kl ON kl.klient_id    = w.klient_id
JOIN egzemplarze e  ON e.egzemplarz_id = w.egzemplarz_id
JOIN produkty    p  ON p.produkt_id    = e.produkt_id
JOIN pracownicy  pr ON pr.pracownik_id = w.pracownik_id
WHERE w.data_zwrotu IS NULL;

COMMENT ON TABLE v_aktywne_wypozyczenia IS
    'Aktywne wypozyczenia z dniami do zwrotu, zwloka i szacowana kara';


-- =============================================================================
--  5. V_ZALEGLOSCI
--     Widok na widoku - tylko rekordy przeterminowane.
--     Techniki: CREATE VIEW oparty na innym VIEW (v_aktywne_wypozyczenia)
-- =============================================================================
PROMPT --- Tworzenie widoku: V_ZALEGLOSCI ---

CREATE VIEW v_zaleglosci AS
SELECT
    wypozyczenie_id,
    klient_id,
    klient,
    email,
    telefon,
    status_konta,
    tytul,
    sygnatura,
    data_wypozyczenia,
    data_planowanego_zwrotu,
    dni_zwloki,
    szacowana_kara
FROM v_aktywne_wypozyczenia
WHERE dni_zwloki > 0;

COMMENT ON TABLE v_zaleglosci IS
    'Przeterminowane wypozyczenia - widok na widoku v_aktywne_wypozyczenia';


-- =============================================================================
--  6. V_HISTORIA_KLIENTA
--     Pelna historia wypozyczen kazdego klienta ze statusem kazdego
--     wypozyczenia i ewentualnymi dniami zwloki.
--     Techniki: JOIN x4, wielopoziomowy CASE, obliczenia na datach
-- =============================================================================
PROMPT --- Tworzenie widoku: V_HISTORIA_KLIENTA ---

CREATE VIEW v_historia_klienta AS
SELECT
    kl.klient_id,
    kl.imie || ' ' || kl.nazwisko                    AS klient,
    kl.status                                         AS status_konta,
    kl.data_rejestracji,
    w.wypozyczenie_id,
    p.tytul,
    e.sygnatura,
    k.nazwa                                           AS kategoria,
    w.data_wypozyczenia,
    w.data_planowanego_zwrotu,
    w.data_zwrotu,
    -- status kazdego wypozyczenia
    CASE
        WHEN w.data_zwrotu IS NULL
             AND TRUNC(SYSDATE) > TRUNC(w.data_planowanego_zwrotu)
             THEN 'PRZETERMINOWANE'
        WHEN w.data_zwrotu IS NULL
             THEN 'AKTYWNE'
        WHEN TRUNC(w.data_zwrotu) > TRUNC(w.data_planowanego_zwrotu)
             THEN 'ZWROCONE Z OPOZNIENIEM'
        ELSE 'ZWROCONE W TERMINIE'
    END                                               AS status_wypozyczenia,
    -- faktyczne lub biezace dni zwloki
    CASE
        WHEN w.data_zwrotu IS NOT NULL
             AND TRUNC(w.data_zwrotu) > TRUNC(w.data_planowanego_zwrotu)
             THEN TRUNC(w.data_zwrotu) - TRUNC(w.data_planowanego_zwrotu)
        WHEN w.data_zwrotu IS NULL
             AND TRUNC(SYSDATE) > TRUNC(w.data_planowanego_zwrotu)
             THEN TRUNC(SYSDATE) - TRUNC(w.data_planowanego_zwrotu)
        ELSE 0
    END                                               AS dni_zwloki,
    -- rzeczywista dlugosc wypozyczenia w dniach
    CASE
        WHEN w.data_zwrotu IS NOT NULL
             THEN TRUNC(w.data_zwrotu) - TRUNC(w.data_wypozyczenia)
        ELSE TRUNC(SYSDATE) - TRUNC(w.data_wypozyczenia)
    END                                               AS dni_wyp
FROM klienci     kl
JOIN wypozyczenia w  ON w.klient_id    = kl.klient_id
JOIN egzemplarze e  ON e.egzemplarz_id = w.egzemplarz_id
JOIN produkty    p  ON p.produkt_id    = e.produkt_id
JOIN kategorie   k  ON k.kategoria_id  = p.kategoria_id;

COMMENT ON TABLE v_historia_klienta IS
    'Pelna historia wypozyczen per klient z obliczonym statusem i dniami zwloki';


-- =============================================================================
--  7. V_PLATNOSCI_NIEZAPLACONE
--     Niezaplacone oplaty i kary - do monitowania dluznikow.
--     Techniki: JOIN x4, filtr na fladze, kolumna wyliczana (dni od wystawienia)
-- =============================================================================
PROMPT --- Tworzenie widoku: V_PLATNOSCI_NIEZAPLACONE ---

CREATE VIEW v_platnosci_niezaplacone AS
SELECT
    pl.platnosc_id,
    kl.klient_id,
    kl.imie || ' ' || kl.nazwisko    AS klient,
    kl.email,
    kl.telefon,
    kl.status                        AS status_konta,
    p.tytul,
    w.wypozyczenie_id,
    pl.typ,
    pl.kwota,
    pl.data_platnosci                AS data_wystawienia,
    TRUNC(SYSDATE) - TRUNC(pl.data_platnosci) AS dni_od_wystawienia
FROM platnosci   pl
JOIN wypozyczenia w  ON w.wypozyczenie_id = pl.wypozyczenie_id
JOIN klienci     kl ON kl.klient_id       = w.klient_id
JOIN egzemplarze e  ON e.egzemplarz_id    = w.egzemplarz_id
JOIN produkty    p  ON p.produkt_id       = e.produkt_id
WHERE pl.czy_zaplacona = 'N';

COMMENT ON TABLE v_platnosci_niezaplacone IS
    'Niezaplacone oplaty i kary z liczbą dni od wystawienia';


-- =============================================================================
--  8. V_STATYSTYKI_PRODUKTOW
--     Statystyki per tytul: liczba wypozyczen, suma przychodow,
--     sredni czas wypozyczenia, proc. zwrotow z opoznieniem.
--     Techniki: LEFT JOIN x4, COUNT DISTINCT, NVL, ROUND, AVG, DECODE
-- =============================================================================
PROMPT --- Tworzenie widoku: V_STATYSTYKI_PRODUKTOW ---

CREATE VIEW v_statystyki_produktow AS
SELECT
    p.produkt_id,
    p.tytul,
    k.nazwa                                             AS kategoria,
    p.stawka_dzienna,
    COUNT(DISTINCT e.egzemplarz_id)                     AS liczba_egzemplarzy,
    COUNT(w.wypozyczenie_id)                            AS liczba_wypozyczen,
    NVL(SUM(CASE WHEN pl.typ = 'oplata' THEN pl.kwota ELSE 0 END), 0)
                                                         AS suma_oplat,
    NVL(SUM(CASE WHEN pl.typ = 'kara'   THEN pl.kwota ELSE 0 END), 0)
                                                         AS suma_kar,
    ROUND(AVG(
        CASE WHEN w.data_zwrotu IS NOT NULL
             THEN TRUNC(w.data_zwrotu) - TRUNC(w.data_wypozyczenia)
        END), 1)                                         AS sredni_czas_wyp_dni,
    COUNT(CASE
        WHEN w.data_zwrotu IS NOT NULL
             AND TRUNC(w.data_zwrotu) > TRUNC(w.data_planowanego_zwrotu)
        THEN 1
    END)                                                 AS zwroty_z_opoznieniem
FROM produkty    p
JOIN kategorie   k  ON k.kategoria_id  = p.kategoria_id
LEFT JOIN egzemplarze  e  ON e.produkt_id      = p.produkt_id
LEFT JOIN wypozyczenia w  ON w.egzemplarz_id   = e.egzemplarz_id
LEFT JOIN platnosci    pl ON pl.wypozyczenie_id = w.wypozyczenie_id
GROUP BY p.produkt_id, p.tytul, k.nazwa, p.stawka_dzienna;

COMMENT ON TABLE v_statystyki_produktow IS
    'Statystyki per tytul: wypozyczenia, przychody, sredni czas, opoznienia';


-- =============================================================================
--  9. MV_PODSUMOWANIE_KATEGORII  -  widok zmaterializowany
--     Agregacja per kategoria: liczba tytulow, egzemplarzy, wypozyczen,
--     srednia stawka, lacznie przychody.
--     Odswiezany recznie (ON DEMAND) - przyklad REFRESH COMPLETE.
-- =============================================================================
PROMPT --- Tworzenie widoku zmaterializowanego: MV_PODSUMOWANIE_KATEGORII ---

CREATE MATERIALIZED VIEW mv_podsumowanie_kategorii
    BUILD IMMEDIATE
    REFRESH COMPLETE ON DEMAND
AS
SELECT
    k.kategoria_id,
    k.nazwa                                  AS kategoria,
    COUNT(DISTINCT p.produkt_id)             AS liczba_tytulow,
    COUNT(DISTINCT e.egzemplarz_id)          AS liczba_egzemplarzy,
    COUNT(DISTINCT w.wypozyczenie_id)        AS liczba_wypozyczen,
    ROUND(AVG(DISTINCT p.stawka_dzienna), 2) AS srednia_stawka,
    NVL(SUM(pl.kwota), 0)                    AS lacznie_przychody
FROM kategorie k
LEFT JOIN produkty     p  ON p.kategoria_id    = k.kategoria_id
LEFT JOIN egzemplarze  e  ON e.produkt_id      = p.produkt_id
LEFT JOIN wypozyczenia w  ON w.egzemplarz_id   = e.egzemplarz_id
LEFT JOIN platnosci    pl ON pl.wypozyczenie_id = w.wypozyczenie_id
                          AND pl.czy_zaplacona  = 'T'
GROUP BY k.kategoria_id, k.nazwa;

COMMENT ON MATERIALIZED VIEW mv_podsumowanie_kategorii IS
    'Zmaterializowany widok per kategoria - odswiezany recznie (DBMS_MVIEW.REFRESH)';


-- =============================================================================
--  10. PODSUMOWANIE
-- =============================================================================
PROMPT
PROMPT =============================================================================
PROMPT  Widoki utworzone pomyslnie.
PROMPT =============================================================================

SET FEEDBACK ON

-- lista utworzonych widokow
SELECT object_name, object_type, status, last_ddl_time
  FROM user_objects
 WHERE object_type IN ('VIEW', 'MATERIALIZED VIEW')
   AND object_name IN (
       'V_KATALOG', 'V_DOSTEPNOSC', 'V_AKTYWNE_WYPOZYCZENIA',
       'V_ZALEGLOSCI', 'V_HISTORIA_KLIENTA',
       'V_PLATNOSCI_NIEZAPLACONE', 'V_STATYSTYKI_PRODUKTOW',
       'MV_PODSUMOWANIE_KATEGORII')
 ORDER BY object_type, object_name;


-- =============================================================================
--  PRZYKLADOWE ZAPYTANIA DO WIDOKOW
--  Mozna uruchamiac niezaleznie po stworzeniu widokow.
-- =============================================================================

PROMPT
PROMPT --- Przykladowe zapytania ---

-- 1. Katalog: ksiazki zagraniczne z tlumaaczem
PROMPT Katalog - tytuly z tlumaaczem:
SELECT tytul, autorzy, kategoria, stawka_dzienna
  FROM v_katalog
 WHERE autorzy LIKE '%[tlumacz]%'
 ORDER BY tytul;

-- 2. Dostepnosc: tytuly, z ktorych mozna teraz wypozyczac
PROMPT Dostepnosc - dostepne tytuly:
SELECT tytul, kategoria, egz_dostepnych, egz_wypozyczonych, egz_lacznie
  FROM v_dostepnosc
 WHERE czy_dostepna = 'TAK'
 ORDER BY egz_dostepnych DESC;

-- 3. Aktywne wypozyczenia koncza sie w ciagu 3 dni lub sa przeterminowane
PROMPT Aktywne - wymagajace uwagi:
SELECT klient, tytul, data_planowanego_zwrotu, dni_zwloki, szacowana_kara, alert
  FROM v_aktywne_wypozyczenia
 WHERE alert != 'W TERMINIE'
 ORDER BY dni_zwloki DESC;

-- 4. Zaleglosci
PROMPT Zaleglosci:
SELECT klient, tytul, data_planowanego_zwrotu, dni_zwloki, szacowana_kara
  FROM v_zaleglosci;

-- 5. Niezaplacone platnosci
PROMPT Niezaplacone platnosci:
SELECT klient, tytul, typ, kwota, dni_od_wystawienia
  FROM v_platnosci_niezaplacone
 ORDER BY kwota DESC;

-- 6. Top 5 najczesciej wypozyczanych ksiazek
PROMPT Top 5 tytuly:
SELECT tytul, kategoria, liczba_wypozyczen, suma_oplat, sredni_czas_wyp_dni
  FROM v_statystyki_produktow
 ORDER BY liczba_wypozyczen DESC
 FETCH FIRST 5 ROWS ONLY;

-- 7. Zestawienie per kategoria (z widoku zmaterializowanego)
PROMPT Kategorie (zmaterializowany widok):
SELECT kategoria, liczba_tytulow, liczba_egzemplarzy,
       liczba_wypozyczen, srednia_stawka, lacznie_przychody
  FROM mv_podsumowanie_kategorii
 ORDER BY liczba_wypozyczen DESC;
