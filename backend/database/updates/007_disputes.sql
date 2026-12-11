ALTER TABLE platform_settings
    ADD COLUMN dispute_window_days INTEGER NOT NULL DEFAULT 3 CHECK (dispute_window_days BETWEEN 1 AND 90);

ALTER TABLE refunds
    ALTER COLUMN payment_id DROP NOT NULL,
    ADD CONSTRAINT ck_refund_fee CHECK (payment_id IS NOT NULL OR reason_type = 'dispute');

CREATE OR REPLACE FUNCTION disputes_guard() RETURNS trigger LANGUAGE plpgsql AS $$
DECLARE
    paid       NUMERIC;
    opener     TEXT;
    tr         trips%ROWTYPE;
BEGIN
    opener := trip_party(NEW.trip_id, NEW.opened_by);
    paid := COALESCE((SELECT p.amount - COALESCE((SELECT SUM(r.amount) FROM refunds r
                                                  WHERE r.payment_id = p.id AND r.reason_type = 'cancellation'), 0)
                      FROM payments p WHERE p.shipment_id = NEW.shipment_id
                        AND (p.method = 'wallet' OR p.collected_on_trip_id = NEW.trip_id)), 0)
            + COALESCE((SELECT cancellation_fee FROM trips WHERE id = NEW.trip_id), 0);

    IF NEW.assigned_to IS NOT NULL AND (TG_OP = 'INSERT' OR NEW.assigned_to IS DISTINCT FROM OLD.assigned_to)
       AND NOT has_role(NEW.assigned_to, 'admin') THEN
        RAISE EXCEPTION 'dispute owner % must be an admin', NEW.assigned_to;
    END IF;

    IF TG_OP = 'INSERT' THEN
        IF opener IS NULL THEN
            RAISE EXCEPTION 'user % is not a party of trip %', NEW.opened_by, NEW.trip_id;
        END IF;
        IF NEW.status <> 'open' OR NEW.resolution IS NOT NULL OR NEW.respondent_statement IS NOT NULL THEN
            RAISE EXCEPTION 'a new dispute starts as open, without a response or resolution';
        END IF;
        IF NEW.requested_amount > paid THEN
            RAISE EXCEPTION 'requested amount % is more than the paid %', NEW.requested_amount, paid;
        END IF;
        SELECT * INTO tr FROM trips WHERE id = NEW.trip_id;
        IF tr.status NOT IN ('delivered', 'cancelled') THEN
            RAISE EXCEPTION 'trip % has not ended: a dispute is opened after it is delivered or cancelled', NEW.trip_id;
        END IF;
        IF now() > COALESCE(tr.delivered_at, tr.cancelled_at)
                   + make_interval(days => (SELECT dispute_window_days FROM platform_settings)) THEN
            RAISE EXCEPTION 'the time to open a dispute on trip % has passed', NEW.trip_id;
        END IF;
        NEW.response_due_at := now() + make_interval(hours => (SELECT dispute_response_hours FROM platform_settings));
        NEW.created_at := now();
        RETURN NEW;
    END IF;

    IF OLD.status IN ('resolved', 'rejected') THEN
        RAISE EXCEPTION 'dispute % is % and final', OLD.id, OLD.status;
    END IF;
    IF (NEW.trip_id, NEW.shipment_id, NEW.opened_by, NEW.reason, NEW.description, NEW.requested_resolution,
        NEW.requested_amount, NEW.response_due_at, NEW.created_at)
       IS DISTINCT FROM
       (OLD.trip_id, OLD.shipment_id, OLD.opened_by, OLD.reason, OLD.description, OLD.requested_resolution,
        OLD.requested_amount, OLD.response_due_at, OLD.created_at) THEN
        RAISE EXCEPTION 'dispute % complaint details cannot change', OLD.id;
    END IF;

    IF NEW.respondent_statement IS DISTINCT FROM OLD.respondent_statement THEN
        IF OLD.respondent_statement IS NOT NULL THEN
            RAISE EXCEPTION 'dispute % already has a response', OLD.id;
        END IF;
        IF trip_party(OLD.trip_id, app_actor_id()) IS NULL OR trip_party(OLD.trip_id, app_actor_id()) = opener THEN
            RAISE EXCEPTION 'only the other party of the trip can respond to dispute %', OLD.id;
        END IF;
        NEW.responded_at := now();
    ELSIF NEW.responded_at IS DISTINCT FROM OLD.responded_at THEN
        RAISE EXCEPTION 'responded_at is set with the response';
    END IF;

    IF NEW.status <> OLD.status THEN
        IF NOT (OLD.status || '>' || NEW.status = ANY (ARRAY[
                'open>awaiting_response', 'open>under_review', 'open>resolved', 'open>rejected',
                'awaiting_response>under_review', 'awaiting_response>resolved', 'awaiting_response>rejected',
                'under_review>awaiting_response', 'under_review>resolved', 'under_review>rejected'])) THEN
            RAISE EXCEPTION 'dispute % cannot go from % to %', OLD.id, OLD.status, NEW.status;
        END IF;
        IF NEW.status IN ('resolved', 'rejected') THEN
            NEW.resolved_at := now();
            NEW.resolved_by := COALESCE(NEW.resolved_by, app_actor_id());
        END IF;
    END IF;

    IF NEW.status = 'resolved' THEN
        IF opener = 'driver' AND NEW.resolution <> 'no_financial_action' THEN
            RAISE EXCEPTION 'a driver''s dispute is resolved without money (no_financial_action)';
        END IF;
        IF COALESCE(NEW.customer_amount, 0) > paid THEN
            RAISE EXCEPTION 'customer amount % is more than the paid %', NEW.customer_amount, paid;
        END IF;
    END IF;
    RETURN NEW;
END$$;

CREATE OR REPLACE FUNCTION refunds_guard() RETURNS trigger LANGUAGE plpgsql
SECURITY DEFINER SET search_path = public, pg_temp AS $$
DECLARE
    p  payments%ROWTYPE;
    d  disputes%ROWTYPE;
BEGIN
    IF NEW.payment_id IS NOT NULL THEN
        SELECT * INTO p FROM payments WHERE id = NEW.payment_id FOR UPDATE;
        IF COALESCE((SELECT SUM(amount) FROM refunds WHERE payment_id = p.id), 0) + NEW.amount > p.amount THEN
            RAISE EXCEPTION 'refunds would exceed the payment of %', p.amount;
        END IF;
    END IF;
    IF NEW.reason_type = 'cancellation' THEN
        IF pg_trigger_depth() < 2 THEN
            RAISE EXCEPTION 'cancellation refunds are made automatically when the shipment is cancelled';
        END IF;
    ELSE
        SELECT * INTO d FROM disputes WHERE id = NEW.dispute_id FOR UPDATE;
        IF d.status IS DISTINCT FROM 'resolved' OR d.resolution NOT IN ('refund_customer', 'split')
           OR COALESCE(d.customer_amount, 0) <= 0 THEN
            RAISE EXCEPTION 'dispute % is not resolved with a refund amount', d.id;
        END IF;
        IF COALESCE((SELECT SUM(amount) FROM refunds WHERE dispute_id = d.id), 0) + NEW.amount > d.customer_amount THEN
            RAISE EXCEPTION 'refunds would exceed the dispute decision of %', d.customer_amount;
        END IF;
        IF NEW.payment_id IS NULL AND COALESCE((
               SELECT SUM(r.amount) FROM refunds r JOIN disputes x ON x.id = r.dispute_id
               WHERE r.payment_id IS NULL AND x.trip_id = d.trip_id), 0) + NEW.amount
           > (SELECT cancellation_fee FROM trips WHERE id = d.trip_id) THEN
            RAISE EXCEPTION 'a refund without a payment is the cancellation fee of trip %, and it would exceed it', d.trip_id;
        END IF;
    END IF;
    NEW.created_by := COALESCE(NEW.created_by, app_actor_id());
    NEW.created_at := now();
    RETURN NEW;
END$$;
