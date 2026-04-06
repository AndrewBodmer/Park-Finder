DROP FUNCTION IF EXISTS find_parks(float, float, int);
DROP TABLE IF EXISTS output_lines;
DROP FUNCTION IF EXISTS distance(float, float, float, float);


CREATE OR REPLACE FUNCTION distance(lat1 float, lon1 float, lat2 float, lon2 float)
    returns float as $$

DECLARE 
    -- Constants
    earthRad constant double precision := 6371; -- radius of earth in km
    km2mi constant double precision := 0.6213712000000166; -- km to miles conversion constant
    -- Computation
    latDiff double precision;
    longDiff double precision;
    a double precision;
    c double precision;
    ans_km double precision;
    ans_mi double precision;

BEGIN
    -- Conversion from degrees to radians
    latDiff := radians(lat2 - lat1);
    longDiff := radians(lon2 - lon1);

    -- Haversine formula computation
    a := sin(latDiff/2)^2 +
        cos(radians(lat1)) * cos(radians(lat2)) *
        sin(longDiff/2)^2;
    c := 2 * atan2(sqrt(a), sqrt(1-a));

    -- km to mi conversion
    ans_km := earthRad * c;
    ans_mi := ans_km * km2mi;

    return ans_mi;

END;
$$ LANGUAGE plpgsql immutable;


CREATE TABLE output_lines(
    parkname text,
    distance varchar(10),
    hours text,
    activities text
) ;


CREATE OR REPLACE FUNCTION find_parks(lat float, lon float, topk int)
    RETURNS setof output_lines AS $$

DECLARE
    resultRow output_lines%ROWTYPE;
    r record;

BEGIN -- Iterate through parks that match criteria
    FOR r IN
        -- Table with closest parks that meet criteria
        WITH closest AS (
            -- Parks in only one state
            SELECT
                p.parkid,
                coalesce(p.fullname, p.name, p.parkid) AS parkname,
                distance(lat, lon, p.latitude::float, p.longitude::float) AS distance
            FROM 
                parks p, park_states ps
            WHERE 
                ps.parkid = p.parkid
            GROUP BY 
                p.parkid,
                coalesce(p.fullname, p.name, p.parkid),
                p.latitude, 
                p.longitude
            HAVING 
                COUNT(DISTINCT ps.state) = 1
            ORDER BY
                distance
            LIMIT topk
        )

        SELECT 
            -- Name, Distance, and Hours
            c.parkname, c.distance, coalesce((
                SELECT 
                    string_agg(
                        ph.weekday || ': ' || 
                        coalesce(ph.opening::text, '') || ' - ' ||
                        coalesce(ph.closing, ''),
                        E'\n'
                        ORDER BY ph.weekday
                    )
                FROM
                    park_hours ph
                WHERE ph.parkid = c.parkid
            ), '') AS hours,
            -- Activities
            coalesce((
                SELECT
                    string_agg(pa.activity, E'\n' ORDER BY pa.activity)
                FROM
                    park_activities pa
                WHERE 
                    pa.parkid = c.parkid
            ), '') AS activities

        FROM
            closest c

        ORDER BY 
            (coalesce((SELECT COUNT(*) FROM place_relatedparks pr WHERE pr.parkid = c.parkid), 0) +
            coalesce((SELECT COUNT(*) FROM people_relatedparks pe WHERE pe.parkid = c.parkid), 0)) DESC,
            c.distance DESC,
            c.parkname
        
        
    LOOP -- assign values to result attributes
        resultRow.parkname := r.parkname;
        resultRow.distance := to_char(r.distance::numeric, 'FM999990.00');
        resultRow.hours := r.hours;
        resultRow.activities := r.activities;

        return NEXT resultRow;

    END LOOP;

    return;

END;
$$ LANGUAGE plpgsql;

SELECT distance(40.702703,-74.015339,42.730793836115076,-73.68176305073406);
SELECT * FROM find_parks(42.730793836115076,-73.68176305073406,10);