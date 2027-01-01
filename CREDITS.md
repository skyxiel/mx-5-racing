# Credits and data attribution

## Vale Proving Ground map
- Road layout and building footprints: © OpenStreetMap contributors, Open Database Licence (ODbL) 1.0. https://www.openstreetmap.org/copyright
- Heights: Contains Environment Agency information © Environment Agency copyright and/or database right 2026. Open Government Licence v3.0. https://www.nationalarchives.gov.uk/doc/open-government-licence/version/3/

The map, its road names and the "Vale Proving Ground" name are our own. No aerial or satellite imagery is used.
The same lines are in `track/geometry/vale_pg_v1.json` (`attribution`) and on the in-game HUD status line on the Vale map.

## British circuits
- Track shapes, corner names, start lines, woods, buildings, gravel traps and other surroundings: © OpenStreetMap contributors, Open Database Licence (ODbL) 1.0. The derived data is in `track/source/osm/uk_circuits_osm.json` and `uk_scenery_osm.json.gz`, and what is built from it in `track/geometry/uk_*` and `track/terrain/uk_*`, under the same licence.
- Heights: Terrain Tiles by Mapzen, from the AWS open data registry. United Kingdom terrain data © Environment Agency copyright and/or database right 2015, all rights reserved. Europe terrain data produced using Copernicus data and information funded by the European Union (EU-DEM layers). Global GMTED2010 and SRTM terrain data courtesy of the U.S. Geological Survey.
- Brooklands (`track/geometry/uk_brooklands*`, `track/terrain/uk_brooklands*`) uses no OpenStreetMap data: its shape comes from published dimensions (RR-270) and the heights above, its surroundings are made up. Not connected with or approved by the Brooklands Museum.

These are unofficial versions. The game is not connected with, or approved by, any of the circuits.

## British hill climbs and rally stages
- Roads, woods, walls, buildings, water and other surroundings: © OpenStreetMap contributors, Open Database Licence (ODbL) 1.0, through the Overture Maps Foundation (release 2026-12-16.0). The derived data is in `track/source/osm/uk_stages_osm.json.gz`, and what is built from it in `track/geometry/uks_*` and `track/terrain/uks_*`, under the same licence.
- Heights: Terrain Tiles by Mapzen, as for the British circuits.
- The Omote-Rokko pass (Kobe, Japan) uses the same two sources; its derived data is in `track/source/osm/touge_osm.json.gz`.

These are unofficial versions. The game is not connected with, or approved by, any of the venues, clubs or events. The forest stages are our own routes.

## Street circuits
- Streets, buildings, water, parks and trees: © OpenStreetMap contributors, Open Database Licence (ODbL) 1.0, through the Overture Maps Foundation (release 2026-12-16.0). The derived data is in `track/source/osm/street_osm.json.gz`, and what is built from it in `track/geometry/st_*` and `track/terrain/st_*`, under the same licence.
- Heights: Terrain Tiles by Mapzen, as for the British circuits, corrected by hand where they are too coarse.

The game is not connected with, or approved by, any city, venue or event. Walls, kerbs, lamps, landmarks and building fronts are our own.

## Kart tracks
- Daytona Milton Keynes, track shape and surroundings: © OpenStreetMap contributors, Open Database Licence (ODbL) 1.0. The derived data is in `track/source/osm/kart_tracks_osm.json.gz`, and what is built from it in `track/geometry/kt_*` and `track/terrain/kt_*`, under the same licence.
- Heights: Terrain Tiles by Mapzen, as for the British circuits.

The game is not connected with, or approved by, Daytona Motorsport, Sodikart, Birel, Rotax or Honda. Names only say what a model represents; the karts and the track's surroundings are our own work.

## Cars
The game is not connected with, or approved by, Mazda or Caterham Cars. Car names only say what a model represents. The 3D models are our own, made in code, with no badges or logos. Sources for the figures are in `docs/RESEARCH_REGISTER.md`.

## Music
The music of the opening and the map intros is our own, made in code (`tools/audio/make_cutscene_music.py`).
