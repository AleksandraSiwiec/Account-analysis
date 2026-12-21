--DANE DOTYCZĄCE KONT
--Określenie daty rejestracji konta oraz kraju na podstawie pierwszej zarejestrowanej sesji użytkownika
WITH account_info AS (
SELECT
acs.account_id,
s.date AS registration_date,
sp.country
FROM data-analytics-mate.DA.account_session AS acs
JOIN data-analytics-mate.DA.session AS s
ON acs.ga_session_id = s.ga_session_id
JOIN data-analytics-mate.DA.session_params AS sp
ON s.ga_session_id = sp.ga_session_id
QUALIFY row_number() over (
PARTITION BY acs.account_id
ORDER BY s.date, s.ga_session_id) = 1),


--zebranie danych dotyczących kont według daty oraz kraju
--parametry dotyczące wysyłki i statusu konta
--w tym CTE dane dotyczące maili ustawione są jako 0, by później można było połączyć część z kontami i mailami razem UNION ALL
konto AS (SELECT
ai.registration_date as date,
ai.country,
a.send_interval,
a.is_verified,
a.is_unsubscribed,
COUNT (DISTINCT a.id) as account_cnt,
0 AS sent_msg,
0 AS open_msg,
0 AS visit_msg
FROM
data-analytics-mate.DA.account as a
JOIN account_info as ai
ON a.id = ai.account_id
GROUP BY ai.registration_date,
ai.country,
a.send_interval,
a.is_verified,
a.is_unsubscribed),




--DANE DOTYCZĄCE WIADOMOŚCI EMAIL




--określenie daty wysłania wiadomości
--informacje o wysłaniu wiadomości połączone z informacjami o ich otwarciu i odwiedzinach
maile AS (SELECT
date_add(s.date,INTERVAL es.sent_date DAY) as date,
sp.country,
a.send_interval,
a.is_verified,
a.is_unsubscribed,
0 as account_cnt,
COUNT(DISTINCT es.id_message) AS sent_msg,
COUNT(DISTINCT eo.id_message) AS open_msg,
COUNT(DISTINCT ev.id_message) AS visit_msg
FROM data-analytics-mate.DA.email_sent as es
LEFT JOIN data-analytics-mate.DA.email_open as eo
ON es.id_message = eo.id_message
LEFT JOIN data-analytics-mate.DA.email_visit as ev
ON es.id_message = ev.id_message
JOIN data-analytics-mate.DA.account_session as acs
ON es.id_account = acs.account_id
JOIN data-analytics-mate.DA.session as s
ON acs.ga_session_id = s.ga_session_id
JOIN data-analytics-mate.DA.session_params as sp
ON s.ga_session_id = sp.ga_session_id
JOIN data-analytics-mate.DA.account as a
ON a.id = es.id_account
GROUP BY
DATE_ADD(s.date, INTERVAL es.sent_date DAY),
sp.country,
a.send_interval,
a.is_verified,
a.is_unsubscribed),




--połączenie danych o kontach i mailach w jedną tabelę za pomocą UNION ALL
all_data AS (
SELECT *
FROM
konto




UNION ALL




SELECT *
FROM
maile),


--agregacja danych
aggregated_data AS (
SELECT
date,
country,
send_interval,
is_verified,
is_unsubscribed,
SUM(account_cnt) AS account_cnt,
SUM(sent_msg) AS sent_msg,
SUM(open_msg) AS open_msg,
SUM(visit_msg) AS visit_msg
FROM all_data
GROUP BY
date,
country,
send_interval,
is_verified,
is_unsubscribed
),




--obliczenie łącznej liczby kont oraz wysłanaych wiadomości dla każdego kraju z użyciem funkcji okna
sumowanie AS (SELECT *,
SUM(account_cnt) OVER (PARTITION BY country) as total_country_account_cnt,
SUM(sent_msg) OVER (PARTITION BY country) as total_country_sent_cnt
FROM aggregated_data),




--określenie rangi krajów na podstawie łącznej liczby kont i łącznej liczby wysłanych wiadomości
--DENSE_RANK - ten sam numer dla kraju z taką samą wartością bez pominięcia kolejnego numeru rankingu
rangi AS(SELECT
*,
DENSE_RANK() OVER (ORDER BY total_country_account_cnt DESC) as rank_total_country_account_cnt,
DENSE_RANK() OVER (ORDER BY total_country_sent_cnt DESC) as rank_total_country_sent_cnt
FROM sumowanie)




--dodanie warunku - zostawienie krajów, które w jednym z dwóch rankingów mieszczą się w pierwszej 10
SELECT
*
FROM rangi
WHERE rank_total_country_account_cnt <= 10 OR rank_total_country_sent_cnt <= 10
ORDER BY
rank_total_country_account_cnt,
rank_total_country_sent_cnt
