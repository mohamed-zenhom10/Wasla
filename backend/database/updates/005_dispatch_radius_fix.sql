ALTER TABLE shipments
    DROP CONSTRAINT shipments_dispatch_radius_m_check,
    ADD CONSTRAINT shipments_dispatch_radius_m_check CHECK (dispatch_radius_m > 0);

ALTER TABLE shipment_groups
    DROP CONSTRAINT shipment_groups_dispatch_radius_m_check,
    ADD CONSTRAINT shipment_groups_dispatch_radius_m_check CHECK (dispatch_radius_m > 0);

CREATE OR REPLACE FUNCTION shipments_dispatch_radius_reset() RETURNS trigger LANGUAGE plpgsql AS $$
BEGIN
    IF NEW.status = 'searching_driver' AND OLD.status <> 'searching_driver' THEN
        NEW.dispatch_radius_m := (SELECT least(5000, dispatch_radius_m) FROM platform_settings);
        NEW.dispatch_radius_updated_at := now();
    END IF;
    RETURN NEW;
END$$;

CREATE FUNCTION shipment_groups_dispatch_radius_reset() RETURNS trigger LANGUAGE plpgsql AS $$
BEGIN
    UPDATE shipment_groups
    SET dispatch_radius_m = (SELECT least(5000, dispatch_radius_m) FROM platform_settings),
        dispatch_radius_updated_at = now()
    WHERE id = NEW.group_id;
    RETURN NULL;
END$$;

CREATE TRIGGER trg_shipments_group_radius_reset
    AFTER UPDATE OF status ON shipments
    FOR EACH ROW
    WHEN (NEW.group_id IS NOT NULL AND NEW.status = 'searching_driver' AND OLD.status <> 'searching_driver')
    EXECUTE FUNCTION shipment_groups_dispatch_radius_reset();
