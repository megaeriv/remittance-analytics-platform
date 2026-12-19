/*
Purpose:
    Build and validate the NovaPay dimensional analytics mart.

Model grains:
    mart.dim_date                 one row per calendar date
    mart.dim_customer             one row per customer
    mart.dim_corridor             one row per remittance corridor/method
    mart.dim_transaction_status   one row per canonical transaction status
    mart.fact_transactions        one row per submitted transaction
    mart.fact_transaction_attempts one row per transaction attempt
    mart.fact_transaction_status_intervals one row per status interval
    mart.fact_customer_monthly_activity one row per customer/month with activity
*/

USE [NovaPayAnalytics];
GO
SET NOCOUNT ON;
SET XACT_ABORT ON;
GO

BEGIN TRY
    BEGIN TRANSACTION;

    DROP VIEW IF EXISTS mart.vw_monthly_operations_metrics;
    DROP VIEW IF EXISTS mart.vw_monthly_activation_metrics;
    DROP VIEW IF EXISTS mart.vw_monthly_business_metrics;

    DROP TABLE IF EXISTS mart.fact_customer_monthly_activity;
    DROP TABLE IF EXISTS mart.fact_transaction_status_intervals;
    DROP TABLE IF EXISTS mart.fact_transaction_attempts;
    DROP TABLE IF EXISTS mart.fact_transactions;
    DROP TABLE IF EXISTS mart.dim_transaction_status;
    DROP TABLE IF EXISTS mart.dim_corridor;
    DROP TABLE IF EXISTS mart.dim_customer;
    DROP TABLE IF EXISTS mart.dim_date;

    CREATE TABLE mart.dim_date
    (
        date_key INT NOT NULL,
        full_date DATE NOT NULL,
        calendar_year SMALLINT NOT NULL,
        calendar_quarter TINYINT NOT NULL,
        month_number TINYINT NOT NULL,
        month_name VARCHAR(20) NOT NULL,
        year_month CHAR(7) NOT NULL,
        month_start_date DATE NOT NULL,
        month_end_date DATE NOT NULL,
        day_of_month TINYINT NOT NULL,
        day_name VARCHAR(20) NOT NULL,
        is_weekend BIT NOT NULL,
        CONSTRAINT PK_mart_dim_date PRIMARY KEY (date_key),
        CONSTRAINT UQ_mart_dim_date_full_date UNIQUE (full_date)
    );

    CREATE TABLE mart.dim_customer
    (
        customer_key BIGINT NOT NULL,
        customer_id BIGINT NOT NULL,
        registration_date_key INT NOT NULL,
        registration_timestamp_utc DATETIME2(3) NOT NULL,
        country_of_residence_code CHAR(2) NOT NULL,
        preferred_currency CHAR(3) NOT NULL,
        acquisition_channel VARCHAR(60) NULL,
        account_status VARCHAR(60) NOT NULL,
        identity_status VARCHAR(40) NOT NULL,
        transaction_eligibility_status VARCHAR(40) NOT NULL,
        marketing_consent BIT NOT NULL,
        first_deposited_date_key INT NULL,
        first_deposited_at_utc DATETIME2(3) NULL,
        has_activated BIT NOT NULL,
        seconds_to_first_successful_transfer BIGINT NULL,
        CONSTRAINT PK_mart_dim_customer PRIMARY KEY (customer_key),
        CONSTRAINT UQ_mart_dim_customer_id UNIQUE (customer_id),
        CONSTRAINT FK_mart_customer_registration_date FOREIGN KEY
            (registration_date_key) REFERENCES mart.dim_date(date_key),
        CONSTRAINT FK_mart_customer_activation_date FOREIGN KEY
            (first_deposited_date_key) REFERENCES mart.dim_date(date_key)
    );

    CREATE TABLE mart.dim_corridor
    (
        corridor_key INT NOT NULL,
        source_country_code CHAR(2) NOT NULL,
        send_currency CHAR(3) NOT NULL,
        destination_country_code CHAR(2) NOT NULL,
        receive_currency CHAR(3) NOT NULL,
        collection_method VARCHAR(30) NOT NULL,
        corridor_code VARCHAR(40) NOT NULL,
        CONSTRAINT PK_mart_dim_corridor PRIMARY KEY (corridor_key),
        CONSTRAINT UQ_mart_dim_corridor UNIQUE
            (source_country_code, send_currency, destination_country_code,
             receive_currency, collection_method),
        CONSTRAINT UQ_mart_dim_corridor_code UNIQUE (corridor_code)
    );

    CREATE TABLE mart.dim_transaction_status
    (
        transaction_status_key SMALLINT NOT NULL,
        transaction_status_code VARCHAR(60) NOT NULL,
        transaction_status_name NVARCHAR(100) NOT NULL,
        is_terminal BIT NOT NULL,
        display_order SMALLINT NULL,
        outcome_group VARCHAR(30) NOT NULL,
        CONSTRAINT PK_mart_dim_transaction_status
            PRIMARY KEY (transaction_status_key),
        CONSTRAINT UQ_mart_dim_transaction_status_code
            UNIQUE (transaction_status_code)
    );

    CREATE TABLE mart.fact_transactions
    (
        transaction_id BIGINT NOT NULL,
        transaction_attempt_id BIGINT NOT NULL,
        customer_key BIGINT NOT NULL,
        corridor_key INT NOT NULL,
        transaction_status_key SMALLINT NOT NULL,
        initiated_date_key INT NOT NULL,
        deposited_date_key INT NULL,
        initiated_at_utc DATETIME2(3) NOT NULL,
        deposited_at_utc DATETIME2(3) NULL,
        send_amount DECIMAL(19,4) NOT NULL,
        send_currency CHAR(3) NOT NULL,
        send_amount_gbp_equivalent DECIMAL(19,4) NOT NULL,
        receive_amount DECIMAL(19,4) NOT NULL,
        receive_currency CHAR(3) NOT NULL,
        transfer_fee DECIMAL(19,4) NOT NULL,
        completed_refund_amount DECIMAL(19,4) NOT NULL,
        net_send_amount DECIMAL(19,4) NOT NULL,
        customer_exchange_rate DECIMAL(19,8) NOT NULL,
        completion_duration_seconds BIGINT NULL,
        completion_duration_minutes DECIMAL(19,4) NULL,
        is_successful_transfer BIT NOT NULL,
        is_failed_transaction BIT NOT NULL,
        is_payment_exception BIT NOT NULL,
        is_compliance_hold BIT NOT NULL,
        has_completed_full_refund BIT NOT NULL,
        met_two_minute_target BIT NOT NULL,
        qualifies_customer_as_active BIT NOT NULL,
        transaction_count SMALLINT NOT NULL
            CONSTRAINT DF_mart_fact_transactions_count DEFAULT (1),
        CONSTRAINT PK_mart_fact_transactions PRIMARY KEY (transaction_id),
        CONSTRAINT FK_mart_transactions_customer FOREIGN KEY
            (customer_key) REFERENCES mart.dim_customer(customer_key),
        CONSTRAINT FK_mart_transactions_corridor FOREIGN KEY
            (corridor_key) REFERENCES mart.dim_corridor(corridor_key),
        CONSTRAINT FK_mart_transactions_status FOREIGN KEY
            (transaction_status_key)
            REFERENCES mart.dim_transaction_status(transaction_status_key),
        CONSTRAINT FK_mart_transactions_initiated_date FOREIGN KEY
            (initiated_date_key) REFERENCES mart.dim_date(date_key),
        CONSTRAINT FK_mart_transactions_deposited_date FOREIGN KEY
            (deposited_date_key) REFERENCES mart.dim_date(date_key)
    );

    CREATE TABLE mart.fact_transaction_attempts
    (
        transaction_attempt_id BIGINT NOT NULL,
        transaction_id BIGINT NULL,
        customer_key BIGINT NOT NULL,
        corridor_key INT NULL,
        started_date_key INT NOT NULL,
        submitted_date_key INT NULL,
        started_at_utc DATETIME2(3) NOT NULL,
        submitted_at_utc DATETIME2(3) NULL,
        attempt_status VARCHAR(60) NOT NULL,
        attempt_outcome_group VARCHAR(40) NOT NULL,
        last_completed_step VARCHAR(100) NULL,
        send_amount DECIMAL(19,4) NULL,
        send_currency CHAR(3) NULL,
        attempt_duration_seconds BIGINT NOT NULL,
        is_submitted BIT NOT NULL,
        is_incomplete_attempt BIT NOT NULL,
        captured_amount BIT NOT NULL,
        captured_beneficiary BIT NOT NULL,
        attempt_count SMALLINT NOT NULL
            CONSTRAINT DF_mart_fact_attempts_count DEFAULT (1),
        CONSTRAINT PK_mart_fact_transaction_attempts
            PRIMARY KEY (transaction_attempt_id),
        CONSTRAINT FK_mart_attempts_customer FOREIGN KEY
            (customer_key) REFERENCES mart.dim_customer(customer_key),
        CONSTRAINT FK_mart_attempts_corridor FOREIGN KEY
            (corridor_key) REFERENCES mart.dim_corridor(corridor_key),
        CONSTRAINT FK_mart_attempts_started_date FOREIGN KEY
            (started_date_key) REFERENCES mart.dim_date(date_key),
        CONSTRAINT FK_mart_attempts_submitted_date FOREIGN KEY
            (submitted_date_key) REFERENCES mart.dim_date(date_key)
    );

    CREATE TABLE mart.fact_transaction_status_intervals
    (
        transaction_status_event_id BIGINT NOT NULL,
        transaction_id BIGINT NOT NULL,
        transaction_status_key SMALLINT NOT NULL,
        status_started_date_key INT NOT NULL,
        status_started_at_utc DATETIME2(3) NOT NULL,
        status_ended_at_utc DATETIME2(3) NULL,
        status_duration_seconds BIGINT NULL,
        is_current_status BIT NOT NULL,
        reason_code VARCHAR(60) NULL,
        source_system VARCHAR(100) NOT NULL,
        CONSTRAINT PK_mart_fact_transaction_status_intervals
            PRIMARY KEY (transaction_status_event_id),
        CONSTRAINT FK_mart_intervals_transaction FOREIGN KEY
            (transaction_id) REFERENCES mart.fact_transactions(transaction_id),
        CONSTRAINT FK_mart_intervals_status FOREIGN KEY
            (transaction_status_key)
            REFERENCES mart.dim_transaction_status(transaction_status_key),
        CONSTRAINT FK_mart_intervals_date FOREIGN KEY
            (status_started_date_key) REFERENCES mart.dim_date(date_key)
    );

    CREATE TABLE mart.fact_customer_monthly_activity
    (
        month_date_key INT NOT NULL,
        customer_key BIGINT NOT NULL,
        registered_customer_count SMALLINT NOT NULL,
        transaction_attempt_count INT NOT NULL,
        incomplete_attempt_count INT NOT NULL,
        initiated_transaction_count INT NOT NULL,
        successful_transaction_count INT NOT NULL,
        failed_transaction_count INT NOT NULL,
        payment_exception_count INT NOT NULL,
        compliance_hold_count INT NOT NULL,
        refunded_transaction_count INT NOT NULL,
        deposited_volume_gbp DECIMAL(19,4) NOT NULL,
        initiated_volume_gbp DECIMAL(19,4) NOT NULL,
        transfer_fee_amount DECIMAL(19,4) NOT NULL,
        is_active_customer BIT NOT NULL,
        CONSTRAINT PK_mart_fact_customer_monthly_activity
            PRIMARY KEY (month_date_key, customer_key),
        CONSTRAINT FK_mart_monthly_activity_date FOREIGN KEY
            (month_date_key) REFERENCES mart.dim_date(date_key),
        CONSTRAINT FK_mart_monthly_activity_customer FOREIGN KEY
            (customer_key) REFERENCES mart.dim_customer(customer_key)
    );

    DECLARE @minimum_date DATE;
    DECLARE @maximum_date DATE;

    SELECT
        @minimum_date = DATEFROMPARTS(YEAR(MIN(event_date)), MONTH(MIN(event_date)), 1),
        @maximum_date = MAX(event_date)
    FROM
    (
        SELECT CONVERT(DATE, registration_timestamp_utc) AS event_date
        FROM stg.customers
        UNION ALL
        SELECT CONVERT(DATE, started_at_utc) FROM stg.transaction_attempts
        UNION ALL
        SELECT CONVERT(DATE, initiated_at_utc) FROM stg.transactions
        UNION ALL
        SELECT CONVERT(DATE, deposited_at_utc) FROM stg.transactions
        WHERE deposited_at_utc IS NOT NULL
        UNION ALL
        SELECT CONVERT(DATE, status_started_at_utc)
        FROM stg.transaction_status_intervals
    ) AS dates;

    ;WITH calendar AS
    (
        SELECT @minimum_date AS full_date
        UNION ALL
        SELECT DATEADD(DAY, 1, full_date)
        FROM calendar
        WHERE full_date < @maximum_date
    )
    INSERT INTO mart.dim_date
    (
        date_key, full_date, calendar_year, calendar_quarter,
        month_number, month_name, year_month, month_start_date,
        month_end_date, day_of_month, day_name, is_weekend
    )
    SELECT
        CONVERT(INT, CONVERT(CHAR(8), full_date, 112)),
        full_date,
        YEAR(full_date),
        DATEPART(QUARTER, full_date),
        MONTH(full_date),
        DATENAME(MONTH, full_date),
        CONVERT(CHAR(7), full_date, 126),
        DATEFROMPARTS(YEAR(full_date), MONTH(full_date), 1),
        EOMONTH(full_date),
        DAY(full_date),
        DATENAME(WEEKDAY, full_date),
        CASE WHEN DATEDIFF(DAY, '19000101', full_date) % 7 IN (5, 6)
             THEN 1 ELSE 0 END
    FROM calendar
    OPTION (MAXRECURSION 0);

    INSERT INTO mart.dim_customer
    (
        customer_key, customer_id, registration_date_key,
        registration_timestamp_utc, country_of_residence_code,
        preferred_currency, acquisition_channel, account_status,
        identity_status, transaction_eligibility_status, marketing_consent,
        first_deposited_date_key, first_deposited_at_utc, has_activated,
        seconds_to_first_successful_transfer
    )
    SELECT
        customer_id,
        customer_id,
        CONVERT(INT, CONVERT(CHAR(8), registration_timestamp_utc, 112)),
        registration_timestamp_utc,
        country_of_residence_code,
        preferred_currency,
        acquisition_channel,
        account_status,
        identity_status,
        transaction_eligibility_status,
        marketing_consent,
        CASE WHEN first_deposited_at_utc IS NULL THEN NULL
             ELSE CONVERT(INT, CONVERT(CHAR(8), first_deposited_at_utc, 112)) END,
        first_deposited_at_utc,
        has_activated,
        seconds_to_first_successful_transfer
    FROM stg.customers;

    ;WITH corridors AS
    (
        SELECT DISTINCT
            c.country_of_residence_code AS source_country_code,
            tr.send_currency,
            b.destination_country_code,
            tr.receive_currency,
            tr.collection_method
        FROM stg.transactions AS tr
        INNER JOIN stg.customers AS c ON c.customer_id = tr.customer_id
        INNER JOIN stg.beneficiaries AS b
            ON b.beneficiary_id = tr.beneficiary_id
    ), numbered AS
    (
        SELECT *, ROW_NUMBER() OVER
        (
            ORDER BY source_country_code, send_currency,
                     destination_country_code, receive_currency,
                     collection_method
        ) AS corridor_key
        FROM corridors
    )
    INSERT INTO mart.dim_corridor
    (
        corridor_key, source_country_code, send_currency,
        destination_country_code, receive_currency,
        collection_method, corridor_code
    )
    SELECT
        corridor_key,
        source_country_code,
        send_currency,
        destination_country_code,
        receive_currency,
        collection_method,
        CONCAT(source_country_code, '-', destination_country_code, '-',
               send_currency, '-', receive_currency, '-', collection_method)
    FROM numbered;

    INSERT INTO mart.dim_transaction_status
    (
        transaction_status_key, transaction_status_code,
        transaction_status_name, is_terminal, display_order, outcome_group
    )
    SELECT
        ROW_NUMBER() OVER (ORDER BY COALESCE(display_order, 32767), status_code),
        status_code,
        status_name,
        is_terminal,
        display_order,
        CASE
            WHEN status_code = 'Deposited' THEN 'Successful'
            WHEN status_code = 'Failed' THEN 'Failed'
            WHEN status_code = 'Refunded' THEN 'Refunded'
            WHEN status_code IN ('ComplianceHold', 'PaymentException')
                THEN 'Exception'
            WHEN is_terminal = 1 THEN 'OtherTerminal'
            ELSE 'InProgress'
        END
    FROM ref.process_statuses
    WHERE process_type_code = 'Transaction';

    INSERT INTO mart.fact_transactions
    (
        transaction_id, transaction_attempt_id, customer_key, corridor_key,
        transaction_status_key, initiated_date_key, deposited_date_key,
        initiated_at_utc, deposited_at_utc, send_amount, send_currency,
        send_amount_gbp_equivalent, receive_amount, receive_currency,
        transfer_fee, completed_refund_amount, net_send_amount,
        customer_exchange_rate, completion_duration_seconds,
        completion_duration_minutes, is_successful_transfer,
        is_failed_transaction, is_payment_exception, is_compliance_hold,
        has_completed_full_refund, met_two_minute_target,
        qualifies_customer_as_active, transaction_count
    )
    SELECT
        tr.transaction_id,
        tr.transaction_attempt_id,
        tr.customer_id,
        co.corridor_key,
        ds.transaction_status_key,
        CONVERT(INT, CONVERT(CHAR(8), tr.initiated_at_utc, 112)),
        CASE WHEN tr.deposited_at_utc IS NULL THEN NULL
             ELSE CONVERT(INT, CONVERT(CHAR(8), tr.deposited_at_utc, 112)) END,
        tr.initiated_at_utc,
        tr.deposited_at_utc,
        tr.send_amount,
        tr.send_currency,
        tr.send_amount_gbp_equivalent,
        tr.receive_amount,
        tr.receive_currency,
        tr.transfer_fee,
        tr.completed_refund_amount,
        tr.net_send_amount,
        tr.customer_exchange_rate,
        tr.completion_duration_seconds,
        tr.completion_duration_minutes,
        tr.is_successful_transfer,
        tr.is_failed_transaction,
        tr.is_payment_exception,
        tr.is_compliance_hold,
        tr.has_completed_full_refund,
        tr.met_two_minute_target,
        tr.qualifies_customer_as_active,
        1
    FROM stg.transactions AS tr
    INNER JOIN stg.customers AS c ON c.customer_id = tr.customer_id
    INNER JOIN stg.beneficiaries AS b ON b.beneficiary_id = tr.beneficiary_id
    INNER JOIN mart.dim_corridor AS co
        ON co.source_country_code = c.country_of_residence_code
       AND co.send_currency = tr.send_currency
       AND co.destination_country_code = b.destination_country_code
       AND co.receive_currency = tr.receive_currency
       AND co.collection_method = tr.collection_method
    INNER JOIN mart.dim_transaction_status AS ds
        ON ds.transaction_status_code = tr.current_transaction_status;

    INSERT INTO mart.fact_transaction_attempts
    (
        transaction_attempt_id, transaction_id, customer_key, corridor_key,
        started_date_key, submitted_date_key, started_at_utc,
        submitted_at_utc, attempt_status, attempt_outcome_group,
        last_completed_step, send_amount, send_currency,
        attempt_duration_seconds, is_submitted, is_incomplete_attempt,
        captured_amount, captured_beneficiary, attempt_count
    )
    SELECT
        ta.transaction_attempt_id,
        ta.transaction_id,
        ta.customer_id,
        co.corridor_key,
        CONVERT(INT, CONVERT(CHAR(8), ta.started_at_utc, 112)),
        CASE WHEN ta.submitted_at_utc IS NULL THEN NULL
             ELSE CONVERT(INT, CONVERT(CHAR(8), ta.submitted_at_utc, 112)) END,
        ta.started_at_utc,
        ta.submitted_at_utc,
        ta.attempt_status,
        ta.attempt_outcome_group,
        ta.last_completed_step,
        ta.send_amount,
        ta.send_currency,
        ta.attempt_duration_seconds,
        ta.is_submitted,
        ta.is_incomplete_attempt,
        ta.captured_amount,
        ta.captured_beneficiary,
        1
    FROM stg.transaction_attempts AS ta
    INNER JOIN stg.customers AS c ON c.customer_id = ta.customer_id
    LEFT JOIN stg.beneficiaries AS b ON b.beneficiary_id = ta.beneficiary_id
    LEFT JOIN mart.dim_corridor AS co
        ON co.source_country_code = c.country_of_residence_code
       AND co.send_currency = ta.send_currency
       AND co.destination_country_code = ta.destination_country_code
       AND co.receive_currency = b.receive_currency
       AND co.collection_method = ta.collection_method;

    INSERT INTO mart.fact_transaction_status_intervals
    (
        transaction_status_event_id, transaction_id,
        transaction_status_key, status_started_date_key,
        status_started_at_utc, status_ended_at_utc,
        status_duration_seconds, is_current_status,
        reason_code, source_system
    )
    SELECT
        si.transaction_status_event_id,
        si.transaction_id,
        ds.transaction_status_key,
        CONVERT(INT, CONVERT(CHAR(8), si.status_started_at_utc, 112)),
        si.status_started_at_utc,
        si.status_ended_at_utc,
        si.status_duration_seconds,
        si.is_current_status,
        si.reason_code,
        si.source_system
    FROM stg.transaction_status_intervals AS si
    INNER JOIN mart.dim_transaction_status AS ds
        ON ds.transaction_status_code = si.canonical_status;

    ;WITH customer_months AS
    (
        SELECT customer_id,
               DATEFROMPARTS(YEAR(registration_timestamp_utc),
                             MONTH(registration_timestamp_utc), 1) AS month_start
        FROM stg.customers
        UNION
        SELECT customer_id,
               DATEFROMPARTS(YEAR(started_at_utc), MONTH(started_at_utc), 1)
        FROM stg.transaction_attempts
        UNION
        SELECT customer_id,
               DATEFROMPARTS(YEAR(initiated_at_utc), MONTH(initiated_at_utc), 1)
        FROM stg.transactions
        UNION
        SELECT customer_id,
               DATEFROMPARTS(YEAR(deposited_at_utc), MONTH(deposited_at_utc), 1)
        FROM stg.transactions
        WHERE deposited_at_utc IS NOT NULL
    ), attempt_metrics AS
    (
        SELECT
            customer_id,
            DATEFROMPARTS(YEAR(started_at_utc), MONTH(started_at_utc), 1)
                AS month_start,
            COUNT_BIG(*) AS attempt_count,
            SUM(CONVERT(BIGINT, is_incomplete_attempt)) AS incomplete_count
        FROM stg.transaction_attempts
        GROUP BY customer_id,
                 DATEFROMPARTS(YEAR(started_at_utc), MONTH(started_at_utc), 1)
    ), initiated_metrics AS
    (
        SELECT
            customer_id,
            DATEFROMPARTS(YEAR(initiated_at_utc), MONTH(initiated_at_utc), 1)
                AS month_start,
            COUNT_BIG(*) AS initiated_count,
            SUM(send_amount_gbp_equivalent) AS initiated_volume,
            SUM(CONVERT(DECIMAL(19,4), CASE WHEN send_currency = 'GBP' THEN transfer_fee ELSE transfer_fee * CONVERT(DECIMAL(19,10), send_amount_gbp_equivalent / NULLIF(send_amount, 0)) END)) AS fee_amount,
            SUM(CONVERT(BIGINT, is_failed_transaction)) AS failed_count,
            SUM(CONVERT(BIGINT, is_payment_exception)) AS exception_count,
            SUM(CONVERT(BIGINT, is_compliance_hold)) AS hold_count,
            SUM(CASE WHEN current_transaction_status = 'Refunded'
                     THEN 1 ELSE 0 END) AS refunded_count
        FROM stg.transactions
        GROUP BY customer_id,
                 DATEFROMPARTS(YEAR(initiated_at_utc), MONTH(initiated_at_utc), 1)
    ), deposited_metrics AS
    (
        SELECT
            customer_id,
            DATEFROMPARTS(YEAR(deposited_at_utc), MONTH(deposited_at_utc), 1)
                AS month_start,
            COUNT_BIG(*) AS successful_count,
            SUM(send_amount_gbp_equivalent) AS deposited_volume
        FROM stg.transactions
        WHERE is_successful_transfer = 1
        GROUP BY customer_id,
                 DATEFROMPARTS(YEAR(deposited_at_utc), MONTH(deposited_at_utc), 1)
    )
    INSERT INTO mart.fact_customer_monthly_activity
    (
        month_date_key, customer_key, registered_customer_count,
        transaction_attempt_count, incomplete_attempt_count,
        initiated_transaction_count, successful_transaction_count,
        failed_transaction_count, payment_exception_count,
        compliance_hold_count, refunded_transaction_count,
        deposited_volume_gbp, initiated_volume_gbp, transfer_fee_amount,
        is_active_customer
    )
    SELECT
        CONVERT(INT, CONVERT(CHAR(8), cm.month_start, 112)),
        cm.customer_id,
        CASE WHEN DATEFROMPARTS(YEAR(c.registration_timestamp_utc),
                                MONTH(c.registration_timestamp_utc), 1)
                       = cm.month_start THEN 1 ELSE 0 END,
        COALESCE(CONVERT(INT, am.attempt_count), 0),
        COALESCE(CONVERT(INT, am.incomplete_count), 0),
        COALESCE(CONVERT(INT, im.initiated_count), 0),
        COALESCE(CONVERT(INT, dm.successful_count), 0),
        COALESCE(CONVERT(INT, im.failed_count), 0),
        COALESCE(CONVERT(INT, im.exception_count), 0),
        COALESCE(CONVERT(INT, im.hold_count), 0),
        COALESCE(CONVERT(INT, im.refunded_count), 0),
        COALESCE(dm.deposited_volume, 0),
        COALESCE(im.initiated_volume, 0),
        COALESCE(im.fee_amount, 0),
        CASE WHEN COALESCE(dm.successful_count, 0) > 0 THEN 1 ELSE 0 END
    FROM customer_months AS cm
    INNER JOIN stg.customers AS c ON c.customer_id = cm.customer_id
    LEFT JOIN attempt_metrics AS am
        ON am.customer_id = cm.customer_id AND am.month_start = cm.month_start
    LEFT JOIN initiated_metrics AS im
        ON im.customer_id = cm.customer_id AND im.month_start = cm.month_start
    LEFT JOIN deposited_metrics AS dm
        ON dm.customer_id = cm.customer_id AND dm.month_start = cm.month_start;

    COMMIT TRANSACTION;
END TRY
BEGIN CATCH
    IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
    THROW;
END CATCH;
GO

CREATE OR ALTER VIEW mart.vw_monthly_business_metrics
AS
SELECT
    a.month_date_key,
    d.month_start_date,
    d.calendar_year,
    d.month_number,
    d.year_month,
    SUM(a.registered_customer_count) AS new_customers,
    SUM(CONVERT(INT, a.is_active_customer)) AS active_customers,
    SUM(a.transaction_attempt_count) AS transaction_attempts,
    SUM(a.incomplete_attempt_count) AS incomplete_attempts,
    SUM(a.initiated_transaction_count) AS initiated_transactions,
    SUM(a.successful_transaction_count) AS successful_transactions,
    SUM(a.failed_transaction_count) AS failed_transactions,
    SUM(a.payment_exception_count) AS payment_exceptions,
    SUM(a.compliance_hold_count) AS compliance_holds,
    SUM(a.refunded_transaction_count) AS refunded_transactions,
    SUM(a.initiated_volume_gbp) AS initiated_volume_gbp,
    SUM(a.deposited_volume_gbp) AS deposited_volume_gbp,
    SUM(a.transfer_fee_amount) AS transfer_fee_gbp,
    CONVERT(DECIMAL(9,4),
        100.0 * SUM(a.incomplete_attempt_count)
        / NULLIF(SUM(a.transaction_attempt_count), 0)) AS incomplete_attempt_rate_pct
FROM mart.fact_customer_monthly_activity AS a
INNER JOIN mart.dim_date AS d ON d.date_key = a.month_date_key
GROUP BY
    a.month_date_key, d.month_start_date, d.calendar_year,
    d.month_number, d.year_month;
GO

CREATE OR ALTER VIEW mart.vw_monthly_activation_metrics
AS
SELECT
    d.date_key AS registration_month_date_key,
    d.month_start_date AS registration_month,
    d.year_month,
    COUNT_BIG(*) AS registered_customers,
    SUM(CASE WHEN c.first_deposited_at_utc IS NOT NULL
                  AND c.first_deposited_at_utc
                      <= DATEADD(DAY, 30, c.registration_timestamp_utc)
             THEN 1 ELSE 0 END) AS activated_within_30_days,
    CONVERT(DECIMAL(9,4),
        100.0 * SUM(CASE WHEN c.first_deposited_at_utc IS NOT NULL
                              AND c.first_deposited_at_utc
                                  <= DATEADD(DAY, 30, c.registration_timestamp_utc)
                         THEN 1 ELSE 0 END)
        / NULLIF(COUNT_BIG(*), 0)) AS activation_rate_30_day_pct
FROM mart.dim_customer AS c
INNER JOIN mart.dim_date AS d
    ON d.full_date = DATEFROMPARTS(YEAR(c.registration_timestamp_utc),
                                   MONTH(c.registration_timestamp_utc), 1)
WHERE c.registration_timestamp_utc
      <= DATEADD(DAY, -30, (SELECT MAX(full_date) FROM mart.dim_date))
GROUP BY d.date_key, d.month_start_date, d.year_month;
GO

CREATE OR ALTER VIEW mart.vw_monthly_operations_metrics
AS
SELECT
    d.date_key AS deposited_month_date_key,
    d.month_start_date AS deposited_month,
    d.year_month,
    COUNT_BIG(*) AS deposited_transactions,
    AVG(t.completion_duration_minutes) AS average_completion_minutes,
    SUM(CONVERT(INT, t.met_two_minute_target)) AS transactions_within_two_minutes,
    CONVERT(DECIMAL(9,4),
        100.0 * SUM(CONVERT(INT, t.met_two_minute_target))
        / NULLIF(COUNT_BIG(*), 0)) AS two_minute_target_rate_pct,
    MIN(t.completion_duration_minutes) AS minimum_completion_minutes,
    MAX(t.completion_duration_minutes) AS maximum_completion_minutes
FROM mart.fact_transactions AS t
INNER JOIN mart.dim_date AS deposited_date
    ON deposited_date.date_key = t.deposited_date_key
INNER JOIN mart.dim_date AS d
    ON d.full_date = deposited_date.month_start_date
WHERE t.is_successful_transfer = 1
GROUP BY d.date_key, d.month_start_date, d.year_month;
GO

DECLARE @checks TABLE
(
    check_number SMALLINT NOT NULL,
    check_name NVARCHAR(200) NOT NULL,
    failed_rows BIGINT NOT NULL
);

INSERT INTO @checks
SELECT 1, N'Expected mart table count', ABS(COUNT_BIG(*) - 8)
FROM sys.tables AS t
INNER JOIN sys.schemas AS s ON s.schema_id = t.schema_id
WHERE s.name = N'mart';

INSERT INTO @checks
SELECT 2, N'Expected mart metric-view count', ABS(COUNT_BIG(*) - 3)
FROM sys.views AS v
INNER JOIN sys.schemas AS s ON s.schema_id = v.schema_id
WHERE s.name = N'mart';

INSERT INTO @checks
SELECT 3, N'Customer dimension reconciles to staging',
       ABS((SELECT COUNT_BIG(*) FROM mart.dim_customer)
         - (SELECT COUNT_BIG(*) FROM stg.customers));

INSERT INTO @checks
SELECT 4, N'Transaction fact reconciles to staging',
       ABS((SELECT COUNT_BIG(*) FROM mart.fact_transactions)
         - (SELECT COUNT_BIG(*) FROM stg.transactions));

INSERT INTO @checks
SELECT 5, N'Attempt fact reconciles to staging',
       ABS((SELECT COUNT_BIG(*) FROM mart.fact_transaction_attempts)
         - (SELECT COUNT_BIG(*) FROM stg.transaction_attempts));

INSERT INTO @checks
SELECT 6, N'Status interval fact reconciles to staging',
       ABS((SELECT COUNT_BIG(*) FROM mart.fact_transaction_status_intervals)
         - (SELECT COUNT_BIG(*) FROM stg.transaction_status_intervals));

INSERT INTO @checks
SELECT 7, N'All transaction dimension keys resolved', COUNT_BIG(*)
FROM mart.fact_transactions
WHERE customer_key IS NULL OR corridor_key IS NULL
   OR transaction_status_key IS NULL OR initiated_date_key IS NULL;

INSERT INTO @checks
SELECT 8, N'Successful transactions have deposit dates', COUNT_BIG(*)
FROM mart.fact_transactions
WHERE is_successful_transfer = 1 AND deposited_date_key IS NULL;

INSERT INTO @checks
SELECT 9, N'No negative transaction duration', COUNT_BIG(*)
FROM mart.fact_transactions
WHERE completion_duration_seconds < 0;

INSERT INTO @checks
SELECT 10, N'Monthly initiated transactions reconcile',
       ABS((SELECT SUM(CONVERT(BIGINT, initiated_transaction_count))
            FROM mart.fact_customer_monthly_activity)
         - (SELECT COUNT_BIG(*) FROM mart.fact_transactions));

INSERT INTO @checks
SELECT 11, N'Monthly successful transactions reconcile',
       ABS((SELECT SUM(CONVERT(BIGINT, successful_transaction_count))
            FROM mart.fact_customer_monthly_activity)
         - (SELECT COUNT_BIG(*) FROM mart.fact_transactions
            WHERE is_successful_transfer = 1));

INSERT INTO @checks
SELECT 12, N'Active customer flag requires successful activity', COUNT_BIG(*)
FROM mart.fact_customer_monthly_activity
WHERE (is_active_customer = 1 AND successful_transaction_count = 0)
   OR (is_active_customer = 0 AND successful_transaction_count > 0);

INSERT INTO @checks
SELECT 13, N'All five designed outcomes represented',
       5 - COUNT_BIG(DISTINCT ds.transaction_status_code)
FROM mart.fact_transactions AS f
INNER JOIN mart.dim_transaction_status AS ds
    ON ds.transaction_status_key = f.transaction_status_key
WHERE ds.transaction_status_code IN
      ('ComplianceHold', 'Deposited', 'Failed', 'PaymentException', 'Refunded');

SELECT
    check_number,
    check_name,
    failed_rows,
    CASE WHEN failed_rows = 0 THEN 'PASS' ELSE 'FAIL' END AS result
FROM @checks
ORDER BY check_number;

SELECT
    (SELECT COUNT_BIG(*) FROM mart.dim_date) AS date_rows,
    (SELECT COUNT_BIG(*) FROM mart.dim_customer) AS customers,
    (SELECT COUNT_BIG(*) FROM mart.dim_corridor) AS corridors,
    (SELECT COUNT_BIG(*) FROM mart.fact_transaction_attempts) AS attempts,
    (SELECT COUNT_BIG(*) FROM mart.fact_transactions) AS transactions,
    (SELECT COUNT_BIG(*) FROM mart.fact_transaction_status_intervals)
        AS status_intervals,
    (SELECT COUNT_BIG(*) FROM mart.fact_customer_monthly_activity)
        AS customer_months;

SELECT TOP (12) *
FROM mart.vw_monthly_business_metrics
ORDER BY month_start_date DESC;

;WITH expected AS
(
    SELECT initiated_date_key / 100 * 100 + 1 AS month_key,
           SUM(CONVERT(DECIMAL(19,4), CASE WHEN send_currency = 'GBP' THEN transfer_fee ELSE transfer_fee * CONVERT(DECIMAL(19,10), send_amount_gbp_equivalent / NULLIF(send_amount, 0)) END)) AS fee_gbp
    FROM mart.fact_transactions
    GROUP BY initiated_date_key / 100 * 100 + 1
)
INSERT INTO @checks
SELECT 14, N'Monthly GBP fees reconcile to transactions', COUNT_BIG(*)
FROM expected AS e
FULL OUTER JOIN mart.vw_monthly_business_metrics AS m
    ON m.month_date_key = e.month_key
WHERE (e.month_key IS NOT NULL AND m.month_date_key IS NULL)
   OR COALESCE(e.fee_gbp, 0) <> COALESCE(m.transfer_fee_gbp, 0);

SELECT check_number, check_name, failed_rows,
       CASE WHEN failed_rows = 0 THEN 'PASS' ELSE 'FAIL' END AS result
FROM @checks
WHERE check_number = 14;

IF EXISTS (SELECT 1 FROM @checks WHERE failed_rows <> 0)
BEGIN
    THROW 51020, 'NovaPay analytics-mart validation failed. Review failed_rows.', 1;
END;

PRINT N'NovaPay analytics mart succeeded: 8 tables, 3 metric views and all 14 checks passed.';
GO
