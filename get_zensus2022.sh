#!/bin/bash

###################################################################################################
# script to create 100m raster cells of Zensus 2022 data (Bevoelkerungszahl im 100 Meter-Gitter)
#
# SPDX-FileCopyrightText: (c) 2019-2026 by Hannes Blitza and Markus Neteler
# SPDX-License-Identifier: Apache-2.0
#
# required: GRASS GIS 8.5+ (uses the default SQLite database backend, no PostgreSQL needed)
#
# original Zensus 2011 version: Hannes Blitza, blitza@terrestris.de
#
# updated for Zensus 2022: the PostgreSQL/PostGIS join with the BKG geogitter polygons is no
# longer needed, since the Zensus 2022 CSV already contains the grid cell center coordinates
# (x_mp_100m, y_mp_100m in EPSG:3035); the CSV is imported as points and rasterized directly
###################################################################################################

# zensus 2022 datasource "Bevoelkerungszahl im 100 Meter-Gitter"
# https://www.destatis.de/DE/Themen/Gesellschaft-Umwelt/Bevoelkerung/Zensus/_zensus-gitterdaten.html
ZENSUS_URL='https://www.destatis.de/static/DE/zensus/gitterdaten/Zensus2022_Bevoelkerungszahl.zip'
CSV='Zensus2022_Bevoelkerungszahl_100m-Gitter.csv'

GRASS=grass85
GISDBASE=${GISDBASE:-$HOME/grassdata}
LOCATION=$GISDBASE/3035_zensus2022

# optional filter for the raster conversion (e.g. "einwohner > 20" as in the old 2011 script)
EINWOHNER_FILTER=''

set -e

if [ -z "$GRASS_VERSION" ] ; then
    #################### outside GRASS GIS: fetch data and start GRASS session ####################

    # download and unzip csv (only the 100m file; skipped if already present)
    if [ ! -f "$CSV" ] ; then
        wget -c "$ZENSUS_URL" -O zensus2022.zip
        unzip -o zensus2022.zip "$CSV"
    fi

    # create location (EPSG:3035, ETRS89-LAEA) if needed
    if [ ! -d "$LOCATION" ] ; then
        $GRASS -c epsg:3035 -e "$LOCATION"
    fi

    # run this script inside the GRASS session
    $GRASS "$LOCATION/PERMANENT" --exec bash "$(readlink -f "$0")" "$PWD/$CSV"
    exit $?
fi

######################## inside GRASS session (SQLite backend) ####################

CSVFILE="$1"

# plausibility: total population in CSV
echo "Einwohner gesamt (CSV):"
awk -F';' 'NR>1 {s+=$4} END {print s}' "$CSVFILE"

# import CSV as point vector map (attribute table is stored in the mapset SQLite database)
v.in.ascii input="$CSVFILE" output=zensus2022_points separator=';' skip=1 x=2 y=3 \
    columns='gitter_id_100m varchar(30), x_mp_100m integer, y_mp_100m integer, einwohner integer' \
    --overwrite --verbose

# set computational region to the 100m grid
# (cell centers are at ...50 m coordinates, aligning to res=100 puts them at the raster cell centers)
g.region -pa vector=zensus2022_points res=100

# rasterize (exactly one point per 100m cell, point located at the cell center)
if [ -n "$EINWOHNER_FILTER" ] ; then
    v.to.rast input=zensus2022_points type=point use=attr attribute_column=einwohner \
        output=zensus2022_raster where="$EINWOHNER_FILTER" memory=4000 --overwrite --verbose
else
    v.to.rast input=zensus2022_points type=point use=attr attribute_column=einwohner \
        output=zensus2022_raster memory=4000 --overwrite --verbose
fi

# plausibility: sum of raster cells should match the CSV sum above
r.univar -g zensus2022_raster | grep 'sum='

# assign a color table suitable for the strongly right-skewed distribution
# (median 15, p99 183, max 3549 inhabitants per 100m cell):
# YlOrBr color gradient with logarithmic breaks
r.colors map=zensus2022_raster --quiet rules=- <<'EOF'
0 255:255:255
1 255:255:204
5 255:237:160
10 254:217:118
25 254:178:76
50 253:141:60
100 252:78:42
250 227:26:28
500 189:0:38
1000 128:0:38
3549 64:0:20
EOF

# install GRASS addons for style export if missing
for ADDON in r.colors.out_sld r.colors.toqml ; do
    if ! command -v $ADDON > /dev/null ; then
        g.extension extension=$ADDON
    fi
done

# export color table as SLD (e.g. for GeoServer) and QML (QGIS)
r.colors.out_sld map=zensus2022_raster style_name="Zensus 2022 Bevoelkerung 100m" \
    output=zensus2022_raster.sld --overwrite --verbose
r.colors.toqml map=zensus2022_raster output=zensus2022_raster.qml --overwrite --verbose

# export as GeoTiff (-c: no colortable, not supported for Int32 GTiff)
r.out.gdal -c input=zensus2022_raster output=zensus2022_raster.tif format=GTiff type=Int32 \
    createopt="COMPRESS=LZW" overviews=4 --overwrite --verbose
