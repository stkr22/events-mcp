-- An event listed with a date but no time is stored as local midnight. Twelve hours later is noon, so a concert
-- known only by its date left every listing hours before it began. Such an event now lasts its whole day; one
-- with a stated time keeps the 12 hours. The zone is fixed because a bad name in a source's config would make
-- every read of this view fail. Same columns as before; only window_end changes.
CREATE OR REPLACE VIEW event_lifecycle AS
SELECT
    e.id, e.source_id, e.venue_id, e.title, e.summary, e.raw_text, e.url,
    e.starts_at, e.ends_at, e.city, e.kind, e.first_seen, e.last_seen,
    e.dedupe_key, e.embedding, e.embedding_model, e.status, e.search,
    w.window_start,
    w.window_end,
    CASE
        WHEN e.kind = 'video' THEN 'published'
        WHEN e.starts_at IS NULL AND e.ends_at IS NULL THEN 'undated'
        WHEN w.window_end < now() THEN 'ended'
        WHEN e.starts_at > now() THEN 'upcoming'
        ELSE 'ongoing'
    END AS lifecycle,
    e.last_seen < now() - greatest(3 * s.scrape_interval, interval '3 days') AS is_stale,
    e.registration_opens_at,
    e.registration_closes_at,
    e.tickets_url,
    CASE
        WHEN e.registration_opens_at IS NULL AND e.registration_closes_at IS NULL AND e.tickets_url IS NULL THEN NULL
        WHEN e.registration_opens_at > now() THEN 'not_yet_open'
        WHEN coalesce(e.registration_closes_at, w.window_end) < now() THEN 'closed'
        ELSE 'open'
    END AS registration_state
FROM events e
JOIN sources s ON s.id = e.source_id
CROSS JOIN LATERAL (
    SELECT
        e.starts_at AS window_start,
        coalesce(
            e.ends_at,
            CASE
                WHEN e.kind = 'video' THEN e.starts_at
                WHEN e.kind IN ('event', 'other') THEN e.starts_at + CASE
                    WHEN (e.starts_at AT TIME ZONE 'Europe/Berlin')::time = '00:00' THEN interval '24 hours'
                    ELSE interval '12 hours'
                END
            END
        ) AS window_end
) w;
