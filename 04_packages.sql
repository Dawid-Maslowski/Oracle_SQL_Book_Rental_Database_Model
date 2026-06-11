-- =============================================================================
--  04_packages.sql  -  Wypozyczalnia ksiazek
--  Pakiety PL/SQL:
--
--  PKG_WYPOZYCZALNIA  (logika biznesowa)
--    Zmienne publiczne:
--      c_stawka_kary      - stala: stawka kary za dzien zwloki (0.50 PLN)
--      c_max_dni_wyp      - stala: max dni wypozyczenia (30)
--      c_max_aktywnych    - stala: max aktywnych wyp. na klienta (5)
--    Typy publiczne:
--      t_info_klienta     - typ rekordowy z informacjami o kliencie
--    Funkcje publiczne:
--      oblicz_kare        - kara za zwloke (wejscie: wypozyczenie_id)
--      sprawdz_dostepnosc - ile egz. dostepnych (wejscie: produkt_id)
--      pobierz_info_klienta - dane klienta + statystyki (OUT: rekord)
--    Procedury publiczne:
--      wypozycz_egzemplarz - obsluga wypozyczenia (transakcja)
--      zwroc_egzemplarz    - obsluga zwrotu (transakcja + wyliczenie kary)
--      nalicz_kary_zaleglosci - kursor po zaleglosci, inserty do platnosci
--    Elementy prywatne (w ciele):
--      loguj_operacje     - prywatna proc. wpisujaca do LOG_AUDYT
--
--  PKG_RAPORTY  (raporty drukowane przez DBMS_OUTPUT)
--    Procedury publiczne:
--      raport_zaleglosci    - kursor jawny z FETCH/CLOSE po przeterminowanych
--      raport_klienta       - historia klienta (kursor FOR)
--      raport_popularnosci  - top N produktow (kursor z parametrem)
-- =============================================================================

SET SERVEROUTPUT ON SIZE UNLIMITED
SET FEEDBACK OFF
SET DEFINE OFF

PROMPT
PROMPT =============================================================================
PROMPT  Wypozyczalnia ksiazek - tworzenie pakietow
PROMPT =============================================================================


-- =============================================================================
--  1. CZYSZCZENIE
-- =============================================================================
PROMPT
PROMPT --- Usuwanie istniejacych pakietow ---

BEGIN
    FOR p IN (SELECT object_name
                FROM user_objects
               WHERE object_type IN ('PACKAGE', 'PACKAGE BODY')
                 AND object_name IN ('PKG_WYPOZYCZALNIA', 'PKG_RAPORTY'))
    LOOP
        EXECUTE IMMEDIATE 'DROP PACKAGE ' || p.object_name;
    END LOOP;
END;
/


-- =============================================================================
--  2. PKG_WYPOZYCZALNIA  -  SPECYFIKACJA
-- =============================================================================
PROMPT
PROMPT --- Tworzenie specyfikacji: PKG_WYPOZYCZALNIA ---

CREATE OR REPLACE PACKAGE pkg_wypozyczalnia AS
    -- =========================================================================
    --  ZMIENNE I STALE PUBLICZNE
    -- =========================================================================
    c_stawka_kary    CONSTANT NUMBER(5,2) := 0.50;   -- PLN za dzien zwloki
    c_max_dni_wyp    CONSTANT PLS_INTEGER := 30;      -- max okres wypozyczenia
    c_max_aktywnych  CONSTANT PLS_INTEGER := 5;       -- max aktywnych na klienta

    -- =========================================================================
    --  TYPY PUBLICZNE
    -- =========================================================================
    TYPE t_info_klienta IS RECORD (
        klient_id           klienci.klient_id%TYPE,
        imie_nazwisko       VARCHAR2(100),
        email               klienci.email%TYPE,
        status              klienci.status%TYPE,
        data_rejestracji    klienci.data_rejestracji%TYPE,
        aktywne_wypoz       PLS_INTEGER,
        historia_wypoz      PLS_INTEGER,
        niezaplacone_kary   NUMBER(7,2)
    );

    -- =========================================================================
    --  WYJATKI UZYTKOWNIKA
    -- =========================================================================
    e_brak_egzemplarza    EXCEPTION;
    e_klient_nieaktywny   EXCEPTION;
    e_limit_wypozyczen    EXCEPTION;
    e_juz_zwrocono        EXCEPTION;
    e_brak_wypozyczenia   EXCEPTION;

    -- =========================================================================
    --  FUNKCJE PUBLICZNE
    -- =========================================================================

    -- Oblicza kare za zwloke dla danego wypozyczenia.
    -- Zwraca 0 jesli wypozyczenie jest w terminie lub juz zwrocone na czas.
    FUNCTION oblicz_kare(
        p_wypozyczenie_id  IN wypozyczenia.wypozyczenie_id%TYPE
    ) RETURN NUMBER;

    -- Sprawdza ile egzemplarzy danego produktu jest dostepnych.
    FUNCTION sprawdz_dostepnosc(
        p_produkt_id  IN produkty.produkt_id%TYPE
    ) RETURN PLS_INTEGER;

    -- Pobiera pelne info o kliencie (dane + statystyki) do rekordu.
    -- Uzywa parametru OUT z typem rekordowym.
    PROCEDURE pobierz_info_klienta(
        p_klient_id    IN  klienci.klient_id%TYPE,
        p_info         OUT t_info_klienta
    );

    -- =========================================================================
    --  PROCEDURY PUBLICZNE
    -- =========================================================================

    -- Obsluguje wypozyczenie: walidacja -> INSERT wypozyczenia
    --   -> UPDATE statusu egz. -> INSERT platnosci.
    -- Parametr OUT zwraca ID nowego wypozyczenia.
    PROCEDURE wypozycz_egzemplarz(
        p_klient_id      IN  klienci.klient_id%TYPE,
        p_egzemplarz_id  IN  egzemplarze.egzemplarz_id%TYPE,
        p_pracownik_id   IN  pracownicy.pracownik_id%TYPE,
        p_dni            IN  PLS_INTEGER DEFAULT 14,
        p_wypoz_id       OUT wypozyczenia.wypozyczenie_id%TYPE
    );

    -- Obsluguje zwrot: UPDATE daty_zwrotu -> UPDATE statusu egz.
    --   -> obliczenie kary -> INSERT platnosci (jesli kara > 0).
    PROCEDURE zwroc_egzemplarz(
        p_wypozyczenie_id  IN wypozyczenia.wypozyczenie_id%TYPE,
        p_pracownik_id     IN pracownicy.pracownik_id%TYPE
    );

    -- Kursor jawny po przeterminowanych wypozyczeniach.
    -- Dla kazdego nalicza kare i wstawia do platnosci (jesli jeszcze nie naliczona).
    -- Zwraca przez OUT liczbe przetworzonych rekordow.
    PROCEDURE nalicz_kary_zaleglosci(
        p_liczba_przetworzonych  OUT PLS_INTEGER
    );

END pkg_wypozyczalnia;
/


-- =============================================================================
--  3. PKG_WYPOZYCZALNIA  -  CIALO
-- =============================================================================
PROMPT --- Tworzenie ciala: PKG_WYPOZYCZALNIA ---

CREATE OR REPLACE PACKAGE BODY pkg_wypozyczalnia AS

    -- =========================================================================
    --  PRYWATNA PROCEDURA - logowanie do LOG_AUDYT
    --  Widoczna tylko wewnatrz ciala pakietu (nie ma jej w specyfikacji).
    -- =========================================================================
    PROCEDURE loguj_operacje(
        p_tabela       IN log_audyt.tabela%TYPE,
        p_id_rekordu   IN log_audyt.id_rekordu%TYPE,
        p_operacja     IN log_audyt.operacja%TYPE,
        p_stary_status IN log_audyt.stary_status%TYPE DEFAULT NULL,
        p_nowy_status  IN log_audyt.nowy_status%TYPE  DEFAULT NULL
    ) IS
    BEGIN
        INSERT INTO log_audyt (
            log_id, tabela, id_rekordu, operacja,
            stary_status, nowy_status, data_zmiany, uzytkownik
        ) VALUES (
            log_audyt_seq.NEXTVAL, p_tabela, p_id_rekordu, p_operacja,
            p_stary_status, p_nowy_status, SYSDATE, USER
        );
    END loguj_operacje;


    -- =========================================================================
    --  FUNKCJA: oblicz_kare
    -- =========================================================================
    FUNCTION oblicz_kare(
        p_wypozyczenie_id  IN wypozyczenia.wypozyczenie_id%TYPE
    ) RETURN NUMBER
    IS
        v_data_plan   wypozyczenia.data_planowanego_zwrotu%TYPE;
        v_data_zwrotu wypozyczenia.data_zwrotu%TYPE;
        v_dni_zwloki  NUMBER;
    BEGIN
        -- pobierz daty z wypozyczenia (kursor niejawny - SELECT INTO)
        SELECT data_planowanego_zwrotu, data_zwrotu
          INTO v_data_plan, v_data_zwrotu
          FROM wypozyczenia
         WHERE wypozyczenie_id = p_wypozyczenie_id;

        -- oblicz dni zwloki
        IF v_data_zwrotu IS NOT NULL THEN
            -- juz zwrocone - liczymy wzgledem daty zwrotu
            v_dni_zwloki := GREATEST(
                TRUNC(v_data_zwrotu) - TRUNC(v_data_plan), 0
            );
        ELSE
            -- jeszcze aktywne - liczymy wzgledem dzisiaj
            v_dni_zwloki := GREATEST(
                TRUNC(SYSDATE) - TRUNC(v_data_plan), 0
            );
        END IF;

        RETURN v_dni_zwloki * c_stawka_kary;

    EXCEPTION
        WHEN NO_DATA_FOUND THEN
            RAISE_APPLICATION_ERROR(-20001,
                'Wypozyczenie #' || p_wypozyczenie_id || ' nie istnieje.');
    END oblicz_kare;


    -- =========================================================================
    --  FUNKCJA: sprawdz_dostepnosc
    -- =========================================================================
    FUNCTION sprawdz_dostepnosc(
        p_produkt_id  IN produkty.produkt_id%TYPE
    ) RETURN PLS_INTEGER
    IS
        v_liczba  PLS_INTEGER;
    BEGIN
        SELECT COUNT(*)
          INTO v_liczba
          FROM egzemplarze
         WHERE produkt_id = p_produkt_id
           AND status = 'dostepny';

        RETURN v_liczba;

    EXCEPTION
        WHEN NO_DATA_FOUND THEN
            RETURN 0;
    END sprawdz_dostepnosc;


    -- =========================================================================
    --  PROCEDURA: pobierz_info_klienta (parametr OUT z typem rekordowym)
    -- =========================================================================
    PROCEDURE pobierz_info_klienta(
        p_klient_id    IN  klienci.klient_id%TYPE,
        p_info         OUT t_info_klienta
    ) IS
    BEGIN
        -- dane klienta
        SELECT klient_id,
               imie || ' ' || nazwisko,
               email,
               status,
               data_rejestracji
          INTO p_info.klient_id,
               p_info.imie_nazwisko,
               p_info.email,
               p_info.status,
               p_info.data_rejestracji
          FROM klienci
         WHERE klient_id = p_klient_id;

        -- aktywne wypozyczenia
        SELECT COUNT(*)
          INTO p_info.aktywne_wypoz
          FROM wypozyczenia
         WHERE klient_id = p_klient_id
           AND data_zwrotu IS NULL;

        -- laczna historia
        SELECT COUNT(*)
          INTO p_info.historia_wypoz
          FROM wypozyczenia
         WHERE klient_id = p_klient_id;

        -- niezaplacone kary
        SELECT NVL(SUM(pl.kwota), 0)
          INTO p_info.niezaplacone_kary
          FROM platnosci pl
          JOIN wypozyczenia w ON w.wypozyczenie_id = pl.wypozyczenie_id
         WHERE w.klient_id = p_klient_id
           AND pl.typ = 'kara'
           AND pl.czy_zaplacona = 'N';

    EXCEPTION
        WHEN NO_DATA_FOUND THEN
            RAISE_APPLICATION_ERROR(-20002,
                'Klient #' || p_klient_id || ' nie istnieje.');
    END pobierz_info_klienta;


    -- =========================================================================
    --  PROCEDURA: wypozycz_egzemplarz
    --  Pelna transakcja z walidacja, DML i obsluga bledow.
    -- =========================================================================
    PROCEDURE wypozycz_egzemplarz(
        p_klient_id      IN  klienci.klient_id%TYPE,
        p_egzemplarz_id  IN  egzemplarze.egzemplarz_id%TYPE,
        p_pracownik_id   IN  pracownicy.pracownik_id%TYPE,
        p_dni            IN  PLS_INTEGER DEFAULT 14,
        p_wypoz_id       OUT wypozyczenia.wypozyczenie_id%TYPE
    ) IS
        v_status_klienta    klienci.status%TYPE;
        v_status_egz        egzemplarze.status%TYPE;
        v_aktywne           PLS_INTEGER;
        v_stawka            produkty.stawka_dzienna%TYPE;
        v_produkt_id        produkty.produkt_id%TYPE;
        v_dni_wyp           PLS_INTEGER := LEAST(p_dni, c_max_dni_wyp);
    BEGIN
        -- 1. Walidacja klienta
        SELECT status
          INTO v_status_klienta
          FROM klienci
         WHERE klient_id = p_klient_id;

        IF v_status_klienta != 'aktywny' THEN
            RAISE e_klient_nieaktywny;
        END IF;

        -- 2. Sprawdz limit aktywnych wypozyczen
        SELECT COUNT(*)
          INTO v_aktywne
          FROM wypozyczenia
         WHERE klient_id = p_klient_id
           AND data_zwrotu IS NULL;

        IF v_aktywne >= c_max_aktywnych THEN
            RAISE e_limit_wypozyczen;
        END IF;

        -- 3. Walidacja egzemplarza
        SELECT e.status, e.produkt_id, p.stawka_dzienna
          INTO v_status_egz, v_produkt_id, v_stawka
          FROM egzemplarze e
          JOIN produkty p ON p.produkt_id = e.produkt_id
         WHERE e.egzemplarz_id = p_egzemplarz_id;

        IF v_status_egz != 'dostepny' THEN
            RAISE e_brak_egzemplarza;
        END IF;

        -- 4. INSERT wypozyczenia
        INSERT INTO wypozyczenia (
            wypozyczenie_id, klient_id, egzemplarz_id, pracownik_id,
            data_wypozyczenia, data_planowanego_zwrotu, data_zwrotu
        ) VALUES (
            wypozyczenia_seq.NEXTVAL, p_klient_id, p_egzemplarz_id,
            p_pracownik_id, SYSDATE, SYSDATE + v_dni_wyp, NULL
        ) RETURNING wypozyczenie_id INTO p_wypoz_id;

        -- 5. UPDATE statusu egzemplarza
        UPDATE egzemplarze
           SET status = 'wypozyczony'
         WHERE egzemplarz_id = p_egzemplarz_id;

        -- 6. INSERT platnosci (oplata za wypozyczenie)
        INSERT INTO platnosci (
            platnosc_id, wypozyczenie_id, kwota, typ,
            data_platnosci, czy_zaplacona
        ) VALUES (
            platnosci_seq.NEXTVAL, p_wypoz_id,
            v_stawka * v_dni_wyp, 'oplata',
            SYSDATE, 'T'
        );

        -- 7. Logowanie
        loguj_operacje('EGZEMPLARZE', p_egzemplarz_id, 'UPDATE',
                       'dostepny', 'wypozyczony');
        loguj_operacje('WYPOZYCZENIA', p_wypoz_id, 'INSERT',
                       NULL, NULL);

        -- 8. Zatwierdzenie
        COMMIT;

        DBMS_OUTPUT.PUT_LINE('Wypozyczenie #' || p_wypoz_id || ' utworzone.');
        DBMS_OUTPUT.PUT_LINE('  Klient: '    || p_klient_id);
        DBMS_OUTPUT.PUT_LINE('  Egzemplarz: '|| p_egzemplarz_id);
        DBMS_OUTPUT.PUT_LINE('  Okres: '     || v_dni_wyp || ' dni');
        DBMS_OUTPUT.PUT_LINE('  Oplata: '    || TO_CHAR(v_stawka * v_dni_wyp, '990.00') || ' PLN');

    EXCEPTION
        WHEN e_klient_nieaktywny THEN
            ROLLBACK;
            RAISE_APPLICATION_ERROR(-20010,
                'Klient #' || p_klient_id || ' nie jest aktywny (status: ' || v_status_klienta || ').');
        WHEN e_limit_wypozyczen THEN
            ROLLBACK;
            RAISE_APPLICATION_ERROR(-20011,
                'Klient #' || p_klient_id || ' osiagnal limit ' || c_max_aktywnych || ' aktywnych wypozyczen.');
        WHEN e_brak_egzemplarza THEN
            ROLLBACK;
            RAISE_APPLICATION_ERROR(-20012,
                'Egzemplarz #' || p_egzemplarz_id || ' nie jest dostepny (status: ' || v_status_egz || ').');
        WHEN NO_DATA_FOUND THEN
            ROLLBACK;
            RAISE_APPLICATION_ERROR(-20013,
                'Nie znaleziono klienta, egzemplarza lub pracownika.');
        WHEN OTHERS THEN
            ROLLBACK;
            RAISE;
    END wypozycz_egzemplarz;


    -- =========================================================================
    --  PROCEDURA: zwroc_egzemplarz
    --  Obsluga zwrotu z automatycznym naliczeniem kary.
    -- =========================================================================
    PROCEDURE zwroc_egzemplarz(
        p_wypozyczenie_id  IN wypozyczenia.wypozyczenie_id%TYPE,
        p_pracownik_id     IN pracownicy.pracownik_id%TYPE
    ) IS
        v_data_zwrotu    wypozyczenia.data_zwrotu%TYPE;
        v_egzemplarz_id  egzemplarze.egzemplarz_id%TYPE;
        v_kara           NUMBER(7,2);
    BEGIN
        -- 1. Pobierz dane wypozyczenia
        SELECT data_zwrotu, egzemplarz_id
          INTO v_data_zwrotu, v_egzemplarz_id
          FROM wypozyczenia
         WHERE wypozyczenie_id = p_wypozyczenie_id;

        -- 2. Sprawdz czy juz nie zwrocono
        IF v_data_zwrotu IS NOT NULL THEN
            RAISE e_juz_zwrocono;
        END IF;

        -- 3. UPDATE daty zwrotu
        UPDATE wypozyczenia
           SET data_zwrotu = SYSDATE
         WHERE wypozyczenie_id = p_wypozyczenie_id;

        -- 4. UPDATE statusu egzemplarza
        UPDATE egzemplarze
           SET status = 'dostepny'
         WHERE egzemplarz_id = v_egzemplarz_id;

        -- 5. Oblicz i nalicz kare (jesli jest)
        v_kara := oblicz_kare(p_wypozyczenie_id);

        IF v_kara > 0 THEN
            INSERT INTO platnosci (
                platnosc_id, wypozyczenie_id, kwota, typ,
                data_platnosci, czy_zaplacona
            ) VALUES (
                platnosci_seq.NEXTVAL, p_wypozyczenie_id,
                v_kara, 'kara', SYSDATE, 'N'
            );
            DBMS_OUTPUT.PUT_LINE('Naliczono kare: ' || TO_CHAR(v_kara, '990.00') || ' PLN');
        END IF;

        -- 6. Logowanie
        loguj_operacje('EGZEMPLARZE', v_egzemplarz_id, 'UPDATE',
                       'wypozyczony', 'dostepny');
        loguj_operacje('WYPOZYCZENIA', p_wypozyczenie_id, 'UPDATE',
                       NULL, NULL);

        -- 7. Zatwierdzenie
        COMMIT;

        DBMS_OUTPUT.PUT_LINE('Wypozyczenie #' || p_wypozyczenie_id || ' zwrocone.');

    EXCEPTION
        WHEN e_juz_zwrocono THEN
            ROLLBACK;
            RAISE_APPLICATION_ERROR(-20020,
                'Wypozyczenie #' || p_wypozyczenie_id || ' zostalo juz zwrocone.');
        WHEN NO_DATA_FOUND THEN
            ROLLBACK;
            RAISE_APPLICATION_ERROR(-20021,
                'Wypozyczenie #' || p_wypozyczenie_id || ' nie istnieje.');
        WHEN OTHERS THEN
            ROLLBACK;
            RAISE;
    END zwroc_egzemplarz;


    -- =========================================================================
    --  PROCEDURA: nalicz_kary_zaleglosci
    --  Kursor jawny iterujacy po przeterminowanych wypozyczeniach.
    --  Dla kazdego sprawdza czy kara juz naliczona - jesli nie, wstawia.
    --  Demonstracja: OPEN, FETCH, CLOSE, %NOTFOUND, %ROWCOUNT
    -- =========================================================================
    PROCEDURE nalicz_kary_zaleglosci(
        p_liczba_przetworzonych  OUT PLS_INTEGER
    ) IS
        -- kursor jawny z parametrem (stawka kary)
        CURSOR c_zaleglosci IS
            SELECT w.wypozyczenie_id,
                   w.klient_id,
                   w.egzemplarz_id,
                   w.data_planowanego_zwrotu,
                   kl.imie || ' ' || kl.nazwisko AS klient,
                   p.tytul,
                   TRUNC(SYSDATE) - TRUNC(w.data_planowanego_zwrotu) AS dni_zwloki
              FROM wypozyczenia w
              JOIN klienci kl    ON kl.klient_id    = w.klient_id
              JOIN egzemplarze e ON e.egzemplarz_id = w.egzemplarz_id
              JOIN produkty p   ON p.produkt_id     = e.produkt_id
             WHERE w.data_zwrotu IS NULL
               AND TRUNC(SYSDATE) > TRUNC(w.data_planowanego_zwrotu)
             ORDER BY dni_zwloki DESC;

        -- zmienne do FETCH
        v_rec           c_zaleglosci%ROWTYPE;
        v_kara          NUMBER(7,2);
        v_juz_naliczona PLS_INTEGER;
        v_licznik       PLS_INTEGER := 0;
    BEGIN
        DBMS_OUTPUT.PUT_LINE('=== PRZETWARZANIE ZALEGLOSCI ===');
        DBMS_OUTPUT.PUT_LINE('Stawka kary: ' || c_stawka_kary || ' PLN/dzien');
        DBMS_OUTPUT.PUT_LINE('');

        -- OPEN kursora
        OPEN c_zaleglosci;

        -- petla FETCH
        LOOP
            FETCH c_zaleglosci INTO v_rec;
            EXIT WHEN c_zaleglosci%NOTFOUND;

            -- oblicz kare
            v_kara := v_rec.dni_zwloki * c_stawka_kary;

            -- sprawdz czy kara juz istnieje w platnosci
            SELECT COUNT(*)
              INTO v_juz_naliczona
              FROM platnosci
             WHERE wypozyczenie_id = v_rec.wypozyczenie_id
               AND typ = 'kara';

            IF v_juz_naliczona = 0 AND v_kara > 0 THEN
                -- wstaw nowa kare
                INSERT INTO platnosci (
                    platnosc_id, wypozyczenie_id, kwota, typ,
                    data_platnosci, czy_zaplacona
                ) VALUES (
                    platnosci_seq.NEXTVAL, v_rec.wypozyczenie_id,
                    v_kara, 'kara', SYSDATE, 'N'
                );

                v_licznik := v_licznik + 1;

                DBMS_OUTPUT.PUT_LINE(
                    'NALICZONA kara: wyp #' || v_rec.wypozyczenie_id
                    || ' | ' || v_rec.klient
                    || ' | "' || v_rec.tytul || '"'
                    || ' | ' || v_rec.dni_zwloki || ' dni zwloki'
                    || ' | ' || TO_CHAR(v_kara, '990.00') || ' PLN'
                );
            ELSE
                DBMS_OUTPUT.PUT_LINE(
                    'POMINIETY:  wyp #' || v_rec.wypozyczenie_id
                    || ' | ' || v_rec.klient
                    || ' | kara juz istnieje (' || v_juz_naliczona || ' rekord/y)'
                );
            END IF;
        END LOOP;

        -- informacja z atrybutu kursora %ROWCOUNT (przed CLOSE!)
        DBMS_OUTPUT.PUT_LINE('');
        DBMS_OUTPUT.PUT_LINE('Przetworzono rekordow: ' || c_zaleglosci%ROWCOUNT);

        -- CLOSE kursora
        CLOSE c_zaleglosci;

        p_liczba_przetworzonych := v_licznik;

        COMMIT;

        DBMS_OUTPUT.PUT_LINE('Naliczono nowych kar: ' || v_licznik);
        DBMS_OUTPUT.PUT_LINE('=== KONIEC PRZETWARZANIA ===');

    EXCEPTION
        WHEN OTHERS THEN
            IF c_zaleglosci%ISOPEN THEN
                CLOSE c_zaleglosci;
            END IF;
            ROLLBACK;
            RAISE;
    END nalicz_kary_zaleglosci;

END pkg_wypozyczalnia;
/


-- =============================================================================
--  4. PKG_RAPORTY  -  SPECYFIKACJA
-- =============================================================================
PROMPT
PROMPT --- Tworzenie specyfikacji: PKG_RAPORTY ---

CREATE OR REPLACE PACKAGE pkg_raporty AS

    -- Raport zaleglosci: lista przeterminowanych wyp.
    -- Demonstracja kursora jawnego z OPEN/FETCH/CLOSE.
    PROCEDURE raport_zaleglosci;

    -- Raport historii klienta: kursor FOR + parametr kursora.
    PROCEDURE raport_klienta(
        p_klient_id  IN klienci.klient_id%TYPE
    );

    -- Raport popularnosci: top N produktow.
    -- Kursor z parametrem (liczba top N).
    PROCEDURE raport_popularnosci(
        p_top_n  IN PLS_INTEGER DEFAULT 10
    );

    -- Raport stanu kasy: podsumowanie platnosci per typ.
    -- Kursor niejawny + SQL%ROWCOUNT.
    PROCEDURE raport_finansowy;

END pkg_raporty;
/


-- =============================================================================
--  5. PKG_RAPORTY  -  CIALO
-- =============================================================================
PROMPT --- Tworzenie ciala: PKG_RAPORTY ---

CREATE OR REPLACE PACKAGE BODY pkg_raporty AS

    -- =========================================================================
    --  RAPORT_ZALEGLOSCI
    --  Kursor jawny: OPEN -> LOOP FETCH -> EXIT WHEN %NOTFOUND -> CLOSE
    -- =========================================================================
    PROCEDURE raport_zaleglosci
    IS
        CURSOR c_zaleg IS
            SELECT w.wypozyczenie_id,
                   kl.imie || ' ' || kl.nazwisko        AS klient,
                   kl.email,
                   kl.telefon,
                   kl.status                             AS status_konta,
                   p.tytul,
                   e.sygnatura,
                   w.data_wypozyczenia,
                   w.data_planowanego_zwrotu,
                   TRUNC(SYSDATE) - TRUNC(w.data_planowanego_zwrotu) AS dni_zwloki
              FROM wypozyczenia w
              JOIN klienci     kl ON kl.klient_id    = w.klient_id
              JOIN egzemplarze e  ON e.egzemplarz_id = w.egzemplarz_id
              JOIN produkty    p  ON p.produkt_id    = e.produkt_id
             WHERE w.data_zwrotu IS NULL
               AND TRUNC(SYSDATE) > TRUNC(w.data_planowanego_zwrotu)
             ORDER BY dni_zwloki DESC;

        v_rec  c_zaleg%ROWTYPE;
    BEGIN
        DBMS_OUTPUT.PUT_LINE('');
        DBMS_OUTPUT.PUT_LINE('====================================================================');
        DBMS_OUTPUT.PUT_LINE('  RAPORT ZALEGLOSCI');
        DBMS_OUTPUT.PUT_LINE('  Data: ' || TO_CHAR(SYSDATE, 'YYYY-MM-DD HH24:MI'));
        DBMS_OUTPUT.PUT_LINE('====================================================================');

        OPEN c_zaleg;
        LOOP
            FETCH c_zaleg INTO v_rec;
            EXIT WHEN c_zaleg%NOTFOUND;

            DBMS_OUTPUT.PUT_LINE('');
            DBMS_OUTPUT.PUT_LINE('  Wyp #' || v_rec.wypozyczenie_id
                || '  |  ' || RPAD(v_rec.klient, 25)
                || '  |  ' || v_rec.tytul);
            DBMS_OUTPUT.PUT_LINE('    Sygnatura: '  || v_rec.sygnatura
                || '  |  Wypozyczono: ' || TO_CHAR(v_rec.data_wypozyczenia, 'YYYY-MM-DD')
                || '  |  Termin: '      || TO_CHAR(v_rec.data_planowanego_zwrotu, 'YYYY-MM-DD'));
            DBMS_OUTPUT.PUT_LINE('    Dni zwloki: '  || v_rec.dni_zwloki
                || '  |  Szac. kara: '   || TO_CHAR(v_rec.dni_zwloki * pkg_wypozyczalnia.c_stawka_kary, '990.00') || ' PLN'
                || '  |  Status konta: ' || v_rec.status_konta);
            DBMS_OUTPUT.PUT_LINE('    Kontakt: '     || v_rec.email || '  |  tel: ' || NVL(v_rec.telefon, '-'));
        END LOOP;

        DBMS_OUTPUT.PUT_LINE('');
        DBMS_OUTPUT.PUT_LINE('  Lacznie przeterminowanych: ' || c_zaleg%ROWCOUNT);
        CLOSE c_zaleg;

        DBMS_OUTPUT.PUT_LINE('====================================================================');
    END raport_zaleglosci;


    -- =========================================================================
    --  RAPORT_KLIENTA
    --  Kursor FOR z parametrem - automatyczne OPEN/FETCH/CLOSE
    -- =========================================================================
    PROCEDURE raport_klienta(
        p_klient_id  IN klienci.klient_id%TYPE
    ) IS
        -- kursor z parametrem
        CURSOR c_historia (cp_klient_id klienci.klient_id%TYPE) IS
            SELECT w.wypozyczenie_id,
                   p.tytul,
                   k.nazwa                               AS kategoria,
                   e.sygnatura,
                   w.data_wypozyczenia,
                   w.data_planowanego_zwrotu,
                   w.data_zwrotu,
                   CASE
                       WHEN w.data_zwrotu IS NULL AND TRUNC(SYSDATE) > TRUNC(w.data_planowanego_zwrotu)
                           THEN 'PRZETERMINOWANE'
                       WHEN w.data_zwrotu IS NULL
                           THEN 'AKTYWNE'
                       WHEN TRUNC(w.data_zwrotu) > TRUNC(w.data_planowanego_zwrotu)
                           THEN 'OPOZNIONE'
                       ELSE 'OK'
                   END AS status_wyp
              FROM wypozyczenia w
              JOIN egzemplarze e ON e.egzemplarz_id = w.egzemplarz_id
              JOIN produkty    p ON p.produkt_id    = e.produkt_id
              JOIN kategorie   k ON k.kategoria_id  = p.kategoria_id
             WHERE w.klient_id = cp_klient_id
             ORDER BY w.data_wypozyczenia DESC;

        v_info  pkg_wypozyczalnia.t_info_klienta;
        v_count PLS_INTEGER := 0;
    BEGIN
        -- uzycie publicznej procedury z drugiego pakietu
        pkg_wypozyczalnia.pobierz_info_klienta(p_klient_id, v_info);

        DBMS_OUTPUT.PUT_LINE('');
        DBMS_OUTPUT.PUT_LINE('====================================================================');
        DBMS_OUTPUT.PUT_LINE('  RAPORT KLIENTA');
        DBMS_OUTPUT.PUT_LINE('====================================================================');
        DBMS_OUTPUT.PUT_LINE('  Klient: '     || v_info.imie_nazwisko || ' (ID: ' || v_info.klient_id || ')');
        DBMS_OUTPUT.PUT_LINE('  Email: '      || v_info.email);
        DBMS_OUTPUT.PUT_LINE('  Status: '     || v_info.status);
        DBMS_OUTPUT.PUT_LINE('  Rejestracja: '|| TO_CHAR(v_info.data_rejestracji, 'YYYY-MM-DD'));
        DBMS_OUTPUT.PUT_LINE('  Aktywne: '    || v_info.aktywne_wypoz
            || '  |  Historia: '  || v_info.historia_wypoz
            || '  |  Niezaplacone kary: ' || TO_CHAR(v_info.niezaplacone_kary, '990.00') || ' PLN');
        DBMS_OUTPUT.PUT_LINE('--------------------------------------------------------------------');

        -- petla FOR - kursor otwierany i zamykany automatycznie
        FOR rec IN c_historia(p_klient_id) LOOP
            v_count := v_count + 1;
            DBMS_OUTPUT.PUT_LINE(
                '  ' || RPAD(rec.status_wyp, 16)
                || '| ' || RPAD(rec.tytul, 35)
                || '| ' || TO_CHAR(rec.data_wypozyczenia, 'YYYY-MM-DD')
                || ' -> ' || NVL(TO_CHAR(rec.data_zwrotu, 'YYYY-MM-DD'), '(aktywne)   ')
                || ' | ' || rec.sygnatura
            );
        END LOOP;

        IF v_count = 0 THEN
            DBMS_OUTPUT.PUT_LINE('  Brak wypozyczen.');
        END IF;

        DBMS_OUTPUT.PUT_LINE('====================================================================');
    END raport_klienta;


    -- =========================================================================
    --  RAPORT_POPULARNOSCI
    --  Kursor z parametrem - top N produktow wg liczby wypozyczen.
    -- =========================================================================
    PROCEDURE raport_popularnosci(
        p_top_n  IN PLS_INTEGER DEFAULT 10
    ) IS
        CURSOR c_top (cp_limit PLS_INTEGER) IS
            SELECT p.tytul,
                   k.nazwa                             AS kategoria,
                   COUNT(w.wypozyczenie_id)             AS liczba_wyp,
                   NVL(SUM(CASE WHEN pl.typ = 'oplata' THEN pl.kwota ELSE 0 END), 0)
                                                       AS przychod,
                   COUNT(DISTINCT e.egzemplarz_id)      AS egzemplarze
              FROM produkty    p
              JOIN kategorie   k  ON k.kategoria_id  = p.kategoria_id
              LEFT JOIN egzemplarze  e  ON e.produkt_id      = p.produkt_id
              LEFT JOIN wypozyczenia w  ON w.egzemplarz_id   = e.egzemplarz_id
              LEFT JOIN platnosci    pl ON pl.wypozyczenie_id = w.wypozyczenie_id
             GROUP BY p.tytul, k.nazwa
             ORDER BY liczba_wyp DESC
             FETCH FIRST cp_limit ROWS ONLY;

        v_poz PLS_INTEGER := 0;
    BEGIN
        DBMS_OUTPUT.PUT_LINE('');
        DBMS_OUTPUT.PUT_LINE('====================================================================');
        DBMS_OUTPUT.PUT_LINE('  TOP ' || p_top_n || ' NAJPOPULARNIEJSZYCH TYTULOW');
        DBMS_OUTPUT.PUT_LINE('====================================================================');
        DBMS_OUTPUT.PUT_LINE(
            '  ' || RPAD('#', 4) || RPAD('Tytul', 35) || RPAD('Kategoria', 25)
            || RPAD('Wyp.', 6) || RPAD('Egz.', 6) || 'Przychod'
        );
        DBMS_OUTPUT.PUT_LINE('  ' || RPAD('-', 90, '-'));

        FOR rec IN c_top(p_top_n) LOOP
            v_poz := v_poz + 1;
            DBMS_OUTPUT.PUT_LINE(
                '  ' || RPAD(v_poz || '.', 4)
                || RPAD(rec.tytul, 35)
                || RPAD(rec.kategoria, 25)
                || RPAD(rec.liczba_wyp, 6)
                || RPAD(rec.egzemplarze, 6)
                || TO_CHAR(rec.przychod, '9990.00') || ' PLN'
            );
        END LOOP;

        DBMS_OUTPUT.PUT_LINE('====================================================================');
    END raport_popularnosci;


    -- =========================================================================
    --  RAPORT_FINANSOWY
    --  Kursor niejawny (SELECT INTO) + SQL%ROWCOUNT
    -- =========================================================================
    PROCEDURE raport_finansowy
    IS
        v_sum_oplat       NUMBER(10,2);
        v_sum_kar         NUMBER(10,2);
        v_sum_niezapl     NUMBER(10,2);
        v_count_platnosci PLS_INTEGER;
        v_count_niezapl   PLS_INTEGER;
    BEGIN
        -- kursory niejawne - kazdy SELECT INTO to osobny kursor
        SELECT NVL(SUM(kwota), 0)
          INTO v_sum_oplat
          FROM platnosci
         WHERE typ = 'oplata' AND czy_zaplacona = 'T';

        SELECT NVL(SUM(kwota), 0)
          INTO v_sum_kar
          FROM platnosci
         WHERE typ = 'kara' AND czy_zaplacona = 'T';

        SELECT NVL(SUM(kwota), 0), COUNT(*)
          INTO v_sum_niezapl, v_count_niezapl
          FROM platnosci
         WHERE czy_zaplacona = 'N';

        -- UPDATE zerowy zeby zademonstrować SQL%ROWCOUNT
        UPDATE platnosci SET kwota = kwota WHERE 1 = 0;
        v_count_platnosci := SQL%ROWCOUNT;  -- zawsze 0 (bo 1=0), ale pokazuje atrybut

        -- wlasciwa wartosc
        SELECT COUNT(*) INTO v_count_platnosci FROM platnosci;

        DBMS_OUTPUT.PUT_LINE('');
        DBMS_OUTPUT.PUT_LINE('====================================================================');
        DBMS_OUTPUT.PUT_LINE('  RAPORT FINANSOWY');
        DBMS_OUTPUT.PUT_LINE('  Data: ' || TO_CHAR(SYSDATE, 'YYYY-MM-DD HH24:MI'));
        DBMS_OUTPUT.PUT_LINE('====================================================================');
        DBMS_OUTPUT.PUT_LINE('  Lacznie platnosci:        ' || v_count_platnosci);
        DBMS_OUTPUT.PUT_LINE('  Suma oplat (zaplacone):   ' || TO_CHAR(v_sum_oplat, '99990.00') || ' PLN');
        DBMS_OUTPUT.PUT_LINE('  Suma kar   (zaplacone):   ' || TO_CHAR(v_sum_kar, '99990.00')   || ' PLN');
        DBMS_OUTPUT.PUT_LINE('  --------------------------------------------------------');
        DBMS_OUTPUT.PUT_LINE('  RAZEM zaplacone:          ' || TO_CHAR(v_sum_oplat + v_sum_kar, '99990.00') || ' PLN');
        DBMS_OUTPUT.PUT_LINE('  --------------------------------------------------------');
        DBMS_OUTPUT.PUT_LINE('  Niezaplacone naleznosci:  ' || v_count_niezapl || ' pozycji');
        DBMS_OUTPUT.PUT_LINE('  Kwota niezaplacona:       ' || TO_CHAR(v_sum_niezapl, '99990.00') || ' PLN');
        DBMS_OUTPUT.PUT_LINE('====================================================================');
    END raport_finansowy;

END pkg_raporty;
/


-- =============================================================================
--  6. KOMPILACJA I SPRAWDZENIE
-- =============================================================================
PROMPT
PROMPT =============================================================================
PROMPT  Pakiety utworzone.
PROMPT =============================================================================

SET FEEDBACK ON

-- sprawdz status kompilacji
SELECT object_name, object_type, status
  FROM user_objects
 WHERE object_type IN ('PACKAGE', 'PACKAGE BODY')
   AND object_name IN ('PKG_WYPOZYCZALNIA', 'PKG_RAPORTY')
 ORDER BY object_name, object_type;

-- pokaz ewentualne bledy kompilacji
SELECT name, type, line, text
  FROM user_errors
 WHERE name IN ('PKG_WYPOZYCZALNIA', 'PKG_RAPORTY')
 ORDER BY name, type, sequence;


-- =============================================================================
--  7. PRZYKLADOWE WYWOLANIA
--     Mozna uruchamiać niezaleznie po kompilacji pakietow.
-- =============================================================================

PROMPT
PROMPT --- Przykladowe wywolania ---

-- 7.1 Sprawdz dostepnosc Wiedzmina (produkt 2)
PROMPT Dostepnosc Wiedzmina:
BEGIN
    DBMS_OUTPUT.PUT_LINE('Dostepne egzemplarze: '
        || pkg_wypozyczalnia.sprawdz_dostepnosc(2));
END;
/

-- 7.2 Oblicz kare za przeterminowane wypozyczenie #17 (Gniew, 14 dni)
PROMPT Kara za wypozyczenie #17:
BEGIN
    DBMS_OUTPUT.PUT_LINE('Kara: '
        || TO_CHAR(pkg_wypozyczalnia.oblicz_kare(17), '990.00') || ' PLN');
END;
/

-- 7.3 Info o kliencie #4
PROMPT Info o kliencie #4:
DECLARE
    v_info  pkg_wypozyczalnia.t_info_klienta;
BEGIN
    pkg_wypozyczalnia.pobierz_info_klienta(4, v_info);
    DBMS_OUTPUT.PUT_LINE('Klient: '   || v_info.imie_nazwisko);
    DBMS_OUTPUT.PUT_LINE('Status: '   || v_info.status);
    DBMS_OUTPUT.PUT_LINE('Aktywne: '  || v_info.aktywne_wypoz);
    DBMS_OUTPUT.PUT_LINE('Historia: ' || v_info.historia_wypoz);
    DBMS_OUTPUT.PUT_LINE('Niezapl. kary: ' || TO_CHAR(v_info.niezaplacone_kary, '990.00') || ' PLN');
END;
/

-- 7.4 Raport zaleglosci
EXEC pkg_raporty.raport_zaleglosci;

-- 7.5 Raport klienta #7
EXEC pkg_raporty.raport_klienta(7);

-- 7.6 Top 5 najpopularniejszych
EXEC pkg_raporty.raport_popularnosci(5);

-- 7.7 Raport finansowy
EXEC pkg_raporty.raport_finansowy;
