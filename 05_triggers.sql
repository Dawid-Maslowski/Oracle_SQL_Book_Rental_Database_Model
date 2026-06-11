-- =============================================================================
--  05_triggers.sql  -  Wypozyczalnia ksiazek
--  Wyzwalacze bazy danych:
--
--  TRG_EGZ_STATUS_AUDYT
--    AFTER UPDATE OF status ON egzemplarze | FOR EACH ROW | WHEN
--    Loguje zmiane statusu egzemplarza do LOG_AUDYT.
--    Uzywa :OLD.status, :NEW.status, klauzuli WHEN.
--
--  TRG_KLIENT_STATUS_AUDYT
--    AFTER UPDATE OF status ON klienci | FOR EACH ROW | WHEN
--    Loguje zmiane statusu konta klienta.
--
--  TRG_REZERWACJA_STATUS_AUDYT
--    AFTER UPDATE OF status ON rezerwacje | FOR EACH ROW | WHEN
--    Loguje zmiane statusu rezerwacji.
--
--  TRG_WYPOZ_BEFORE_INSERT
--    BEFORE INSERT ON wypozyczenia | FOR EACH ROW
--    Walidacja: klient aktywny, egzemplarz dostepny.
--    Automatyczne ustawianie data_wypozyczenia na SYSDATE.
--
--  TRG_REZERWACJA_WALIDACJA
--    BEFORE INSERT ON rezerwacje | FOR EACH ROW
--    Walidacja: klient aktywny, brak duplikatu rezerwacji.
--
--  TRG_WYPOZ_BLOKUJ_DELETE
--    BEFORE DELETE ON wypozyczenia | FOR EACH ROW
--    Blokuje usuwanie aktywnych wypozyczen (:OLD.data_zwrotu IS NULL).
--
--  UWAGA: Pakiet PKG_WYPOZYCZALNIA rowniez loguje operacje przez wlasna
--  procedurze loguj_operacje(). Wyzwalacze audytowe dzialaja NIEZALEZNIE
--  i lapia tez zmiany robione recznym DML-em, poza pakietem.
-- =============================================================================

SET SERVEROUTPUT ON SIZE UNLIMITED
SET FEEDBACK OFF
SET DEFINE OFF

PROMPT
PROMPT =============================================================================
PROMPT  Wypozyczalnia ksiazek - tworzenie wyzwalaczy
PROMPT =============================================================================


-- =============================================================================
--  1. CZYSZCZENIE
-- =============================================================================
PROMPT
PROMPT --- Usuwanie istniejacych wyzwalaczy ---

BEGIN
    FOR t IN (SELECT trigger_name
                FROM user_triggers
               WHERE trigger_name IN (
                     'TRG_EGZ_STATUS_AUDYT',
                     'TRG_KLIENT_STATUS_AUDYT',
                     'TRG_REZERWACJA_STATUS_AUDYT',
                     'TRG_WYPOZ_BEFORE_INSERT',
                     'TRG_REZERWACJA_WALIDACJA',
                     'TRG_WYPOZ_BLOKUJ_DELETE'))
    LOOP
        EXECUTE IMMEDIATE 'DROP TRIGGER ' || t.trigger_name;
    END LOOP;
END;
/


-- =============================================================================
--  2. TRG_EGZ_STATUS_AUDYT
--     AFTER UPDATE OF status ON egzemplarze  |  FOR EACH ROW
--
--     Reaguje TYLKO gdy kolumna status sie zmienila (WHEN + OF status).
--     Wpisuje do LOG_AUDYT stary i nowy status.
--     Pokrywa wszystkie scenariusze:
--       dostepny -> wypozyczony  (wypozyczenie)
--       wypozyczony -> dostepny  (zwrot)
--       dostepny -> w naprawie   (awaria)
--       w naprawie -> dostepny   (naprawa zakonczona)
--       * -> wycofany            (wycofanie egzemplarza)
-- =============================================================================
PROMPT --- Tworzenie wyzwalacza: TRG_EGZ_STATUS_AUDYT ---

CREATE OR REPLACE TRIGGER trg_egz_status_audyt
    AFTER UPDATE OF status ON egzemplarze
    FOR EACH ROW
    WHEN (OLD.status != NEW.status)
BEGIN
    INSERT INTO log_audyt (
        log_id,
        tabela,
        id_rekordu,
        operacja,
        stary_status,
        nowy_status,
        data_zmiany,
        uzytkownik
    ) VALUES (
        log_audyt_seq.NEXTVAL,
        'EGZEMPLARZE',
        :NEW.egzemplarz_id,
        'UPDATE',
        :OLD.status,
        :NEW.status,
        SYSDATE,
        USER
    );
END trg_egz_status_audyt;
/


-- =============================================================================
--  3. TRG_KLIENT_STATUS_AUDYT
--     AFTER UPDATE OF status ON klienci  |  FOR EACH ROW
--
--     Loguje zmiane statusu konta klienta (aktywny/zawieszony/zablokowany).
--     Dodatkowo wyswietla informacje w DBMS_OUTPUT.
-- =============================================================================
PROMPT --- Tworzenie wyzwalacza: TRG_KLIENT_STATUS_AUDYT ---

CREATE OR REPLACE TRIGGER trg_klient_status_audyt
    AFTER UPDATE OF status ON klienci
    FOR EACH ROW
    WHEN (OLD.status != NEW.status)
BEGIN
    INSERT INTO log_audyt (
        log_id,
        tabela,
        id_rekordu,
        operacja,
        stary_status,
        nowy_status,
        data_zmiany,
        uzytkownik
    ) VALUES (
        log_audyt_seq.NEXTVAL,
        'KLIENCI',
        :NEW.klient_id,
        'UPDATE',
        :OLD.status,
        :NEW.status,
        SYSDATE,
        USER
    );

    DBMS_OUTPUT.PUT_LINE(
        '[TRIGGER] Zmiana statusu klienta #' || :NEW.klient_id
        || ' (' || :NEW.imie || ' ' || :NEW.nazwisko || '): '
        || :OLD.status || ' -> ' || :NEW.status
    );
END trg_klient_status_audyt;
/


-- =============================================================================
--  4. TRG_REZERWACJA_STATUS_AUDYT
--     AFTER UPDATE OF status ON rezerwacje  |  FOR EACH ROW
--
--     Loguje zmiane statusu rezerwacji (oczekujaca/zrealizowana/anulowana).
-- =============================================================================
PROMPT --- Tworzenie wyzwalacza: TRG_REZERWACJA_STATUS_AUDYT ---

CREATE OR REPLACE TRIGGER trg_rezerwacja_status_audyt
    AFTER UPDATE OF status ON rezerwacje
    FOR EACH ROW
    WHEN (OLD.status != NEW.status)
BEGIN
    INSERT INTO log_audyt (
        log_id,
        tabela,
        id_rekordu,
        operacja,
        stary_status,
        nowy_status,
        data_zmiany,
        uzytkownik
    ) VALUES (
        log_audyt_seq.NEXTVAL,
        'REZERWACJE',
        :NEW.rezerwacja_id,
        'UPDATE',
        :OLD.status,
        :NEW.status,
        SYSDATE,
        USER
    );
END trg_rezerwacja_status_audyt;
/


-- =============================================================================
--  5. TRG_WYPOZ_BEFORE_INSERT
--     BEFORE INSERT ON wypozyczenia  |  FOR EACH ROW
--
--     Siatka bezpieczenstwa - walidacja PRZED wstawieniem wypozyczenia.
--     Nawet jesli ktos pominie pakiet i zrobi INSERT recznie, trigger
--     nie pozwoli na niespojne dane.
--
--     Sprawdza:
--       a) klient ma status 'aktywny'
--       b) egzemplarz ma status 'dostepny'
--       c) data_planowanego_zwrotu > data_wypozyczenia
--
--     Dodatkowo:
--       - ustawia data_wypozyczenia na SYSDATE jesli NULL
--       - ustawia wypozyczenie_id z sekwencji jesli NULL
-- =============================================================================
PROMPT --- Tworzenie wyzwalacza: TRG_WYPOZ_BEFORE_INSERT ---

CREATE OR REPLACE TRIGGER trg_wypoz_before_insert
    BEFORE INSERT ON wypozyczenia
    FOR EACH ROW
DECLARE
    v_status_klienta  klienci.status%TYPE;
    v_status_egz      egzemplarze.status%TYPE;
BEGIN
    -- auto-generowanie ID jesli nie podano
    IF :NEW.wypozyczenie_id IS NULL THEN
        :NEW.wypozyczenie_id := wypozyczenia_seq.NEXTVAL;
    END IF;

    -- auto-ustawienie daty wypozyczenia
    IF :NEW.data_wypozyczenia IS NULL THEN
        :NEW.data_wypozyczenia := SYSDATE;
    END IF;

    -- walidacja klienta
    BEGIN
        SELECT status
          INTO v_status_klienta
          FROM klienci
         WHERE klient_id = :NEW.klient_id;
    EXCEPTION
        WHEN NO_DATA_FOUND THEN
            RAISE_APPLICATION_ERROR(-20030,
                'Klient #' || :NEW.klient_id || ' nie istnieje.');
    END;

    IF v_status_klienta != 'aktywny' THEN
        RAISE_APPLICATION_ERROR(-20031,
            'Klient #' || :NEW.klient_id
            || ' nie jest aktywny (status: ' || v_status_klienta || '). '
            || 'Nie mozna utworzyc wypozyczenia.');
    END IF;

    -- walidacja egzemplarza
    BEGIN
        SELECT status
          INTO v_status_egz
          FROM egzemplarze
         WHERE egzemplarz_id = :NEW.egzemplarz_id;
    EXCEPTION
        WHEN NO_DATA_FOUND THEN
            RAISE_APPLICATION_ERROR(-20032,
                'Egzemplarz #' || :NEW.egzemplarz_id || ' nie istnieje.');
    END;

    IF v_status_egz != 'dostepny' THEN
        RAISE_APPLICATION_ERROR(-20033,
            'Egzemplarz #' || :NEW.egzemplarz_id
            || ' nie jest dostepny (status: ' || v_status_egz || '). '
            || 'Nie mozna utworzyc wypozyczenia.');
    END IF;

    -- walidacja dat
    IF :NEW.data_planowanego_zwrotu <= :NEW.data_wypozyczenia THEN
        RAISE_APPLICATION_ERROR(-20034,
            'Data planowanego zwrotu musi byc pozniejsza niz data wypozyczenia.');
    END IF;

END trg_wypoz_before_insert;
/


-- =============================================================================
--  6. TRG_REZERWACJA_WALIDACJA
--     BEFORE INSERT ON rezerwacje  |  FOR EACH ROW
--
--     Sprawdza:
--       a) klient aktywny
--       b) brak aktywnej rezerwacji tego samego tytulu przez tego klienta
--       c) ustawia date rezerwacji na SYSDATE jesli NULL
-- =============================================================================
PROMPT --- Tworzenie wyzwalacza: TRG_REZERWACJA_WALIDACJA ---

CREATE OR REPLACE TRIGGER trg_rezerwacja_walidacja
    BEFORE INSERT ON rezerwacje
    FOR EACH ROW
DECLARE
    v_status_klienta  klienci.status%TYPE;
    v_duplikat        PLS_INTEGER;
BEGIN
    -- auto-generowanie ID
    IF :NEW.rezerwacja_id IS NULL THEN
        :NEW.rezerwacja_id := rezerwacje_seq.NEXTVAL;
    END IF;

    -- auto-data
    IF :NEW.data_rezerwacji IS NULL THEN
        :NEW.data_rezerwacji := SYSDATE;
    END IF;

    -- auto-status
    IF :NEW.status IS NULL THEN
        :NEW.status := 'oczekujaca';
    END IF;

    -- walidacja klienta
    BEGIN
        SELECT status
          INTO v_status_klienta
          FROM klienci
         WHERE klient_id = :NEW.klient_id;
    EXCEPTION
        WHEN NO_DATA_FOUND THEN
            RAISE_APPLICATION_ERROR(-20040,
                'Klient #' || :NEW.klient_id || ' nie istnieje.');
    END;

    IF v_status_klienta != 'aktywny' THEN
        RAISE_APPLICATION_ERROR(-20041,
            'Klient #' || :NEW.klient_id
            || ' nie jest aktywny. Nie mozna utworzyc rezerwacji.');
    END IF;

    -- sprawdz duplikat aktywnej rezerwacji
    SELECT COUNT(*)
      INTO v_duplikat
      FROM rezerwacje
     WHERE klient_id  = :NEW.klient_id
       AND produkt_id = :NEW.produkt_id
       AND status     = 'oczekujaca';

    IF v_duplikat > 0 THEN
        RAISE_APPLICATION_ERROR(-20042,
            'Klient #' || :NEW.klient_id
            || ' ma juz aktywna rezerwacje na produkt #' || :NEW.produkt_id || '.');
    END IF;

END trg_rezerwacja_walidacja;
/


-- =============================================================================
--  7. TRG_WYPOZ_BLOKUJ_DELETE
--     BEFORE DELETE ON wypozyczenia  |  FOR EACH ROW
--
--     Blokuje usuwanie aktywnych wypozyczen (tych bez daty zwrotu).
--     Zakonczone wypozyczenia mozna usunac (np. archiwizacja).
--     Demonstracja: :OLD w BEFORE DELETE, RAISE_APPLICATION_ERROR.
-- =============================================================================
PROMPT --- Tworzenie wyzwalacza: TRG_WYPOZ_BLOKUJ_DELETE ---

CREATE OR REPLACE TRIGGER trg_wypoz_blokuj_delete
    BEFORE DELETE ON wypozyczenia
    FOR EACH ROW
BEGIN
    IF :OLD.data_zwrotu IS NULL THEN
        RAISE_APPLICATION_ERROR(-20050,
            'Nie mozna usunac aktywnego wypozyczenia #' || :OLD.wypozyczenie_id
            || '. Najpierw zarejestruj zwrot.');
    END IF;

    -- logowanie usunietego rekordu
    INSERT INTO log_audyt (
        log_id, tabela, id_rekordu, operacja,
        stary_status, nowy_status, data_zmiany, uzytkownik
    ) VALUES (
        log_audyt_seq.NEXTVAL, 'WYPOZYCZENIA', :OLD.wypozyczenie_id,
        'DELETE', NULL, NULL, SYSDATE, USER
    );

    DBMS_OUTPUT.PUT_LINE(
        '[TRIGGER] Usunieto wypozyczenie #' || :OLD.wypozyczenie_id
        || ' (klient #' || :OLD.klient_id
        || ', egz #' || :OLD.egzemplarz_id || ')'
    );
END trg_wypoz_blokuj_delete;
/


-- =============================================================================
--  8. KOMPILACJA I SPRAWDZENIE
-- =============================================================================
PROMPT
PROMPT =============================================================================
PROMPT  Wyzwalacze utworzone.
PROMPT =============================================================================

SET FEEDBACK ON

-- status wyzwalaczy
SELECT trigger_name, trigger_type, triggering_event,
       table_name, status
  FROM user_triggers
 WHERE trigger_name IN (
       'TRG_EGZ_STATUS_AUDYT',
       'TRG_KLIENT_STATUS_AUDYT',
       'TRG_REZERWACJA_STATUS_AUDYT',
       'TRG_WYPOZ_BEFORE_INSERT',
       'TRG_REZERWACJA_WALIDACJA',
       'TRG_WYPOZ_BLOKUJ_DELETE')
 ORDER BY table_name, trigger_name;

-- ewentualne bledy kompilacji
SELECT name, type, line, text
  FROM user_errors
 WHERE name LIKE 'TRG_%'
 ORDER BY name, sequence;


-- =============================================================================
--  9. TESTY WYZWALACZY
--     Kazdy test sprawdza jeden scenariusz i cofa zmiany (ROLLBACK).
-- =============================================================================
PROMPT
PROMPT --- Testy wyzwalaczy ---

-- 9.1 Test audytu zmiany statusu egzemplarza
PROMPT
PROMPT Test 1: Zmiana statusu egzemplarza (dostepny -> w naprawie)
DECLARE
    v_count_before  PLS_INTEGER;
    v_count_after   PLS_INTEGER;
BEGIN
    SELECT COUNT(*) INTO v_count_before FROM log_audyt WHERE tabela = 'EGZEMPLARZE';

    -- egz 60 (Stara Basn) - zmien na 'w naprawie'
    UPDATE egzemplarze SET status = 'w naprawie' WHERE egzemplarz_id = 60;

    SELECT COUNT(*) INTO v_count_after FROM log_audyt WHERE tabela = 'EGZEMPLARZE';

    DBMS_OUTPUT.PUT_LINE('  Log EGZEMPLARZE: ' || v_count_before || ' -> ' || v_count_after
        || ' (powinno byc +1)');

    -- pokaz ostatni wpis
    FOR rec IN (SELECT * FROM log_audyt WHERE tabela = 'EGZEMPLARZE'
                 ORDER BY log_id DESC FETCH FIRST 1 ROW ONLY) LOOP
        DBMS_OUTPUT.PUT_LINE('  Wpis: ' || rec.stary_status || ' -> ' || rec.nowy_status
            || ' | egz #' || rec.id_rekordu || ' | ' || rec.uzytkownik);
    END LOOP;

    ROLLBACK;
    DBMS_OUTPUT.PUT_LINE('  (ROLLBACK - dane przywrocone)');
END;
/

-- 9.2 Test audytu zmiany statusu klienta
PROMPT
PROMPT Test 2: Zmiana statusu klienta (aktywny -> zawieszony)
DECLARE
    v_count_before  PLS_INTEGER;
    v_count_after   PLS_INTEGER;
BEGIN
    SELECT COUNT(*) INTO v_count_before FROM log_audyt WHERE tabela = 'KLIENCI';

    UPDATE klienci SET status = 'zawieszony' WHERE klient_id = 1;

    SELECT COUNT(*) INTO v_count_after FROM log_audyt WHERE tabela = 'KLIENCI';

    DBMS_OUTPUT.PUT_LINE('  Log KLIENCI: ' || v_count_before || ' -> ' || v_count_after
        || ' (powinno byc +1)');

    ROLLBACK;
    DBMS_OUTPUT.PUT_LINE('  (ROLLBACK)');
END;
/

-- 9.3 Test blokady wypozyczenia nieaktywnego klienta
PROMPT
PROMPT Test 3: Proba wypozyczenia przez zablokowanego klienta (powinien byc blad)
BEGIN
    -- klient 20 ma status 'zablokowany', egz 60 jest 'dostepny'
    INSERT INTO wypozyczenia (
        wypozyczenie_id, klient_id, egzemplarz_id, pracownik_id,
        data_wypozyczenia, data_planowanego_zwrotu, data_zwrotu
    ) VALUES (
        wypozyczenia_seq.NEXTVAL, 20, 60, 3,
        SYSDATE, SYSDATE + 14, NULL
    );

    DBMS_OUTPUT.PUT_LINE('  BLAD: INSERT powinien zostac zablokowany!');
    ROLLBACK;
EXCEPTION
    WHEN OTHERS THEN
        DBMS_OUTPUT.PUT_LINE('  OK - trigger zablokowal: ' || SQLERRM);
        ROLLBACK;
END;
/

-- 9.4 Test blokady usuwania aktywnego wypozyczenia
PROMPT
PROMPT Test 4: Proba usuniecia aktywnego wypozyczenia (powinien byc blad)
BEGIN
    -- wyp 1 ma data_zwrotu IS NULL (aktywne)
    DELETE FROM wypozyczenia WHERE wypozyczenie_id = 1;

    DBMS_OUTPUT.PUT_LINE('  BLAD: DELETE powinien zostac zablokowany!');
    ROLLBACK;
EXCEPTION
    WHEN OTHERS THEN
        DBMS_OUTPUT.PUT_LINE('  OK - trigger zablokowal: ' || SQLERRM);
        ROLLBACK;
END;
/

-- 9.5 Test blokady duplikatu rezerwacji
PROMPT
PROMPT Test 5: Proba zduplikowanej rezerwacji (powinien byc blad)
BEGIN
    -- klient 5 juz ma rezerwacje na produkt 2 (oczekujaca)
    INSERT INTO rezerwacje (
        rezerwacja_id, klient_id, produkt_id, data_rezerwacji, status
    ) VALUES (
        rezerwacje_seq.NEXTVAL, 5, 2, SYSDATE, 'oczekujaca'
    );

    DBMS_OUTPUT.PUT_LINE('  BLAD: INSERT powinien zostac zablokowany!');
    ROLLBACK;
EXCEPTION
    WHEN OTHERS THEN
        DBMS_OUTPUT.PUT_LINE('  OK - trigger zablokowal: ' || SQLERRM);
        ROLLBACK;
END;
/

-- 9.6 Test poprawnego usuniecia zakonczonego wypozyczenia
PROMPT
PROMPT Test 6: Usuniecie zakonczonego wypozyczenia (powinno przejsc)
DECLARE
    v_count_before PLS_INTEGER;
    v_count_after  PLS_INTEGER;
BEGIN
    SELECT COUNT(*) INTO v_count_before FROM wypozyczenia;

    -- wyp 21 ma data_zwrotu != NULL (zakonczone)
    -- najpierw usuwamy powiazana platnosc (FK), potem wypozyczenie
    DELETE FROM platnosci WHERE wypozyczenie_id = 21;
    DELETE FROM wypozyczenia WHERE wypozyczenie_id = 21;

    SELECT COUNT(*) INTO v_count_after FROM wypozyczenia;

    DBMS_OUTPUT.PUT_LINE('  Wypozyczenia: ' || v_count_before || ' -> ' || v_count_after
        || ' (powinno byc -1)');

    ROLLBACK;
    DBMS_OUTPUT.PUT_LINE('  (ROLLBACK)');
END;
/

PROMPT
PROMPT =============================================================================
PROMPT  Testy zakonczone.
PROMPT =============================================================================


-- =============================================================================
--  10. DEMONSTRACJA EFEKTOW WYZWALACZY
--      Triggery dzialaja "w cieniu" - ich efekty widac w tabeli LOG_AUDYT
--      oraz jako blokady niepoprawnych operacji.
--
--      Ponizej: zmiana statusu egzemplarza z COMMITem, zeby wpis
--      zostal na stale i mozna go bylo zobaczyc w LOG_AUDYT.
-- =============================================================================
PROMPT
PROMPT --- Demonstracja: zmiana statusu egzemplarza (trwala) ---

-- Zmieniamy egzemplarz 60 (Stara Basn) na 'w naprawie' - trigger zapisze to do LOG_AUDYT
UPDATE egzemplarze SET status = 'w naprawie' WHERE egzemplarz_id = 60;
COMMIT;

-- Przywracamy do 'dostepny' - trigger zapisze kolejna zmiane
UPDATE egzemplarze SET status = 'dostepny' WHERE egzemplarz_id = 60;
COMMIT;

PROMPT
PROMPT --- Gdzie widac efekty triggerow? ---
PROMPT
PROMPT  Zapytanie 1: Ostatnie wpisy w LOG_AUDYT (dodane przez triggery)
SELECT log_id, tabela, id_rekordu, operacja,
       stary_status, nowy_status,
       TO_CHAR(data_zmiany, 'YYYY-MM-DD HH24:MI:SS') AS data_zmiany,
       uzytkownik
  FROM log_audyt
 WHERE log_id >= 100
 ORDER BY log_id DESC
 FETCH FIRST 10 ROWS ONLY;

PROMPT
PROMPT  Zapytanie 2: Ile wpisow w LOG_AUDYT per tabela
SELECT tabela, COUNT(*) AS liczba_wpisow
  FROM log_audyt
 GROUP BY tabela
 ORDER BY liczba_wpisow DESC;

PROMPT
PROMPT  Zapytanie 3: Wszystkie wyzwalacze w schemacie
SELECT trigger_name,
       triggering_event,
       table_name,
       CASE WHEN trigger_type LIKE '%EACH ROW%' THEN 'wierszowy' ELSE 'instrukcyjny' END AS typ,
       CASE WHEN status = 'ENABLED' THEN 'aktywny' ELSE 'wylaczony' END AS stan
  FROM user_triggers
 WHERE trigger_name LIKE 'TRG_%'
 ORDER BY table_name, trigger_name;
