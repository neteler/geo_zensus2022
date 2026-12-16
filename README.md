# geo_zensus2022

Erstellung des Zensus-2022-Bevölkerungsrasters im 100-Meter-Gitter mit GRASS GIS 8.5.

## Zweck

Dieses Repository enthält ein Bash-Skript (`get_zensus2022.sh`), das die
[Zensus-2022-Bevölkerungszahl im 100 Meter-Gitter](https://www.destatis.de/DE/Themen/Gesellschaft-Umwelt/Bevoelkerung/Zensus2022/_inhalt.html)
des Statistischen Bundesamtes (Destatis) als 100-m-Raster in GRASS GIS 8.5 aufbereitet.

Im Gegensatz zum alten Zensus-2011-Workflow wird hier **keine PostgreSQL/PostGIS-Datenbank**
und kein Join mit den BKG-Geogitter-Polygonen mehr benötigt. Die Zensus-2022-CSV enthält
bereits die exakten Zellmittelpunkt-Koordinaten (`x_mp_100m`, `y_mp_100m` in EPSG:3035),
die direkt als Punkte importiert und rasterisiert werden.

## Voraussetzungen

- **GRASS GIS 8.5 oder höher** (Befehl `grass85` im `PATH`)
- **wget** und **unzip** (zum Herunterladen und Entpacken der Zensus-Daten)
- Optional: GRASS-Addons `r.colors.out_sld` und `r.colors.toqml` (werden automatisch installiert, falls fehlt)

Keine PostgreSQL/PostGIS-Installation erforderlich.

## Verarbeitete Daten

| Quelle | Inhalt |
|--------|--------|
| `Zensus2022_Bevoelkerungszahl_100m-Gitter.csv` | Bevölkerungszahl pro 100-m-Gitterzelle, ca. 3.088.037 Zeilen |
| Koordinaten | `x_mp_100m`, `y_mp_100m` (EPSG:3035 / ETRS89-LAEA) |
| Gesamteinwohner (Plausibilitätscheck) | **82.570.995** |

Download-Quelle: https://www.destatis.de/static/DE/zensus/gitterdaten/Zensus2022_Bevoelkerungszahl.zip

## Ablauf des Skripts

1. **Download & Entpack** der 100-m-CSV von Destatis (übersprungen, wenn bereits vorhanden)
2. **GRASS-Location** `3035_zensus2022` (EPSG:3035) anlegen, falls noch nicht vorhanden
3. **CSV-Import** als Punkt-Vektorkarte (`v.in.ascii`); die Attributtabelle wird in der
   internen GRASS-SQLite-Datenbank des Mapsets gespeichert
4. **Rechenregion** auf das 100-m-Gitter ausrichten (`g.region res=100`)
5. **Rasterisierung** der Punkte zu einer 100-m-Rasterkarte (`v.to.rast`)
   – optional mit Einwohner-Filter (`EINWOHNER_FILTER`, z. B. `"einwohner > 20"`)
6. **Plausibilitätscheck**: Summe der Rasterzellen muss mit der CSV-Summe übereinstimmen
7. **Farbtabelle** zuweisen (YlOrBr-Farbverlauf mit logaritmischen Stufen, passend zur
   stark rechtssteilen Verteilung; Median 15, p99 183, max 3549 Einwohner pro Zelle)
8. **Style-Export** als SLD (für GeoServer) und QML (für QGIS)
9. **GeoTIFF-Export** (`r.out.gdal`, Int32, LZW-Kompression, 4 Overviews)

## Ausgabe

- `zensus2022_raster` – GRASS-Rasterkarte (100 m, Int32)
- `zensus2022_raster.sld` – SLD-Stildatei (GeoServer)
- `zensus2022_raster.qml` – QML-Stildatei (QGIS)
- `zensus2022_raster.tif` – GeoTIFF (6402 × 8586 Zellen, 100 m, ETRS89/LAEA, LZW, 4 Overviews)

## Verwendung

```bash
./get_zensus2022.sh
```

Das Skript lädt die Daten selbstständig herunter, startet eine GRASS-Session und führt alle
Schritte nicht-interaktiv aus (`grass --exec`).

## Geschichte

Das Skript basiert auf dem ursprünglichen [Zensus-2011-Skript](https://github.com/hblitza/geo_zensus11)
von Hannes Blitza (blitza@terrestris.de) und wurde für Zensus 2022 angepasst:
- Wegfall von PostgreSQL/PostGIS und `shp2pgsql`
- Wegfall des BKG-Geogitter-Joins (~1,1 GB, ~40 Mio. Polygone)
- Direkter CSV-zu-Punkte-zu-Raster-Workflow in GRASS GIS mit SQLite-Backend

## Lizenz

Apache-2.0, siehe `LICENSES/Apache-2.0.txt`
