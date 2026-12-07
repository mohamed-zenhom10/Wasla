CREATE FUNCTION chat_trip_active(p_trip BIGINT, p_group BIGINT, p_driver BIGINT) RETURNS BOOLEAN
LANGUAGE sql STABLE AS $$
    SELECT EXISTS (
        SELECT 1 FROM trips
        WHERE status NOT IN ('delivered', 'cancelled')
          AND CASE WHEN p_trip IS NOT NULL THEN id = p_trip ELSE group_id = p_group AND driver_id = p_driver END)
$$;

UPDATE conversations
SET closed_at = now()
WHERE closed_at IS NULL AND NOT chat_trip_active(trip_id, group_id, driver_id);

CREATE OR REPLACE FUNCTION conversations_guard() RETURNS trigger LANGUAGE plpgsql AS $$
BEGIN
    IF NEW.group_id IS NOT NULL AND NOT EXISTS (
           SELECT 1 FROM trips WHERE group_id = NEW.group_id AND driver_id = NEW.driver_id) THEN
        RAISE EXCEPTION 'driver % has no trip in group %', NEW.driver_id, NEW.group_id;
    END IF;
    NEW.closed_at := CASE WHEN chat_trip_active(NEW.trip_id, NEW.group_id, NEW.driver_id) THEN NULL ELSE now() END;
    RETURN NEW;
END$$;

CREATE FUNCTION conversations_update_guard() RETURNS trigger LANGUAGE plpgsql AS $$
BEGIN
    IF (to_jsonb(NEW) - 'closed_at') IS DISTINCT FROM (to_jsonb(OLD) - 'closed_at') THEN
        RAISE EXCEPTION 'conversation % cannot be changed', OLD.id;
    END IF;
    IF NEW.closed_at IS DISTINCT FROM OLD.closed_at AND (pg_trigger_depth() < 2 OR OLD.closed_at IS NOT NULL) THEN
        RAISE EXCEPTION 'conversation % is closed by the database when the trip ends', OLD.id;
    END IF;
    RETURN NEW;
END$$;
CREATE TRIGGER trg_conversations_update_guard BEFORE UPDATE ON conversations
    FOR EACH ROW EXECUTE FUNCTION conversations_update_guard();

CREATE OR REPLACE FUNCTION messages_guard() RETURNS trigger LANGUAGE plpgsql AS $$
DECLARE
    c        conversations%ROWTYPE;
    allowed  BOOLEAN;
BEGIN
    SELECT * INTO c FROM conversations WHERE id = NEW.conversation_id;
    IF c.closed_at IS NOT NULL OR NOT chat_trip_active(c.trip_id, c.group_id, c.driver_id) THEN
        RAISE EXCEPTION 'conversation % is closed', c.id;
    END IF;
    IF c.trip_id IS NOT NULL THEN
        allowed := trip_party(c.trip_id, NEW.sender_id) IS NOT NULL;
    ELSE
        allowed := NEW.sender_id = c.driver_id
                   OR NEW.sender_id = (SELECT customer_id FROM shipment_groups WHERE id = c.group_id);
    END IF;
    IF NOT allowed THEN
        RAISE EXCEPTION 'user % is not part of conversation %', NEW.sender_id, c.id;
    END IF;
    RETURN NEW;
END$$;

CREATE FUNCTION trips_close_conversation() RETURNS trigger LANGUAGE plpgsql AS $$
BEGIN
    UPDATE conversations
    SET closed_at = now()
    WHERE closed_at IS NULL
      AND (trip_id = NEW.id OR (NEW.group_id IS NOT NULL AND group_id = NEW.group_id AND driver_id = NEW.driver_id))
      AND NOT chat_trip_active(trip_id, group_id, driver_id);
    RETURN NULL;
END$$;
CREATE TRIGGER trg_trips_close_conversation
    AFTER UPDATE OF status ON trips
    FOR EACH ROW
    WHEN (NEW.status IN ('delivered', 'cancelled') AND OLD.status NOT IN ('delivered', 'cancelled'))
    EXECUTE FUNCTION trips_close_conversation();
