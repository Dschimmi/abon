-- ============================================================================
-- ABON – All Biomes on Nauvis: Zentrale Tuning-Konfiguration
-- ============================================================================
-- [EN] WARNING: All default values in this file were carefully tuned through
--      extensive playtesting. Changing these parameters can have a major
--      impact on world generation, biome distribution, game balance, and
--      performance. Only modify values if you understand what they do!
--
-- [DE] ACHTUNG: Alle Standardwerte in dieser Datei wurden durch ausführliche
--      Playtests ermittelt und aufeinander abgestimmt. Änderungen an diesen
--      Parametern können erhebliche Auswirkungen auf Weltgenerierung,
--      Biom-Verteilung, Spielbalance und Performance haben. Ändere Werte nur,
--      wenn du genau verstehst, was sie bewirken!
--
-- [PL] UWAGA: Wszystkie domyślne wartości w tym pliku zostały dobrane w
--      szczegółowych testach rozgrywki. Zmiana tych parametrów może mieć
--      poważny wpływ na generowanie świata, rozmieszczenie biomów, balans gry
--      oraz wydajność. Modyfikuj je wyłącznie, jeśli wiesz, co robisz!
-- 
-- ============================================================================
-- Diese Datei sammelt fortgeschrittene Feintuning-Werte, die über die
-- normalen Mod-Einstellungen im Spiel hinausgehen.
--
-- Nach jeder Änderung hier muss Factorio neu gestartet werden.
-- Änderungen wirken nur auf NEU generierte Chunks (oder neue Karten).
-- ============================================================================

---@class AbonConfig
---@field aquilo_elev_base number
---@field aquilo_elev_per_pct number
---@field aquilo_elev_ref_pct number
---@field fulgora_elev_base number
---@field fulgora_elev_per_pct number
---@field fulgora_elev_ref_pct number
---@field mega_scale_factor number
---@field mega_base_radius_ratio number
---@field supercell_max_radius_ratio number
---@field mega_nauvis_share_factor number
---@field raster_rotation_deg number
---@field inner_jitter number
---@field mega_jitter number
---@field inner_warp_scale_ratio number
---@field mega_warp_scale_ratio number
---@field inner_warp_amp_ratio number
---@field mega_warp_amp_ratio number
---@field quadrant_warp_scale_ratio number
---@field quadrant_warp_amp_ratio number
---@field demolisher_grid_factor number
---@field demolisher_min_territory_size integer
---@field vulcanus_lava_border_margin number
---@field protect_nauvis_ores boolean
---@field block_oil_and_ammoniacal_oceans boolean
---@field enable_resource_fallback boolean
---@field resource_fallback_chunk_threshold integer
---@field resource_fallback_ore_radius integer
---@field resource_fallback_ore_amount integer
---@field resource_fallback_vent_count integer
---@field resource_fallback_vent_amount integer
---@type AbonConfig
return {

  -- --------------------------------------------------------------------------
  -- 1. FESTLAND-ANTEIL IN AQUILO & FULGORA
  -- --------------------------------------------------------------------------
  -- Diese Werte verschieben die interne Geländehöhe ("elevation") NUR
  -- innerhalb der jeweiligen Biom-Inseln auf Nauvis. Die echten Planeten
  -- Aquilo und Fulgora (falls aktiviert) bleiben komplett unverändert.
  --
  -- Berechnungsformel:
  --   elevation_offset = elev_base + (Mod-Einstellung_% - elev_ref_pct) * elev_per_pct
  --
  -- Hinweis: Diese Zahlen stammen aus realen Messungen von Factorio 2.1.
  -- Ein HÖHERER Offset bedeutet MEHR festes Land und WENIGER Meer.
  -- --------------------------------------------------------------------------

  -- Aquilo: In Vanilla liegt fast alles außerhalb der Startinsel unter 0 (= Ammoniakmeer).
  -- Standard-Rechnung bei 60 %: 15.2 + (60 - 50) * 0.04 = +15.60
  aquilo_elev_base = 15.2,      -- Höhenverschiebung bei genau 50 % Landanteil
  aquilo_elev_per_pct = 0.04,   -- Wie stark sich die Höhe pro 1 %-Punkt der Mod-Einstellung ändert
  aquilo_elev_ref_pct = 50,     -- Bezugspunkt in % für aquilo_elev_base (nicht ohne Grund ändern)

  -- Fulgora: In Vanilla liegt die Grenze Ölmeer/Festland ungefähr bei Höhe ~70.
  -- Standard-Rechnung bei 60 %: 0.0 + (60 - 25) * 1.5 = +52.50 (~55 % Land im Playtest)
  fulgora_elev_base = 0.0,      -- Höhenverschiebung bei genau 25 % Landanteil (Vanilla-Basiswert)
  fulgora_elev_per_pct = 1.5,   -- Wie stark sich die Höhe pro 1 %-Punkt der Mod-Einstellung ändert
  fulgora_elev_ref_pct = 25,    -- Bezugspunkt in % für fulgora_elev_base (nicht ohne Grund ändern)


  -- --------------------------------------------------------------------------
  -- 2. GRÖSSE & DICHTE DER ÄUSSEREN MEGA-BIOM-INSELN
  -- --------------------------------------------------------------------------
  -- Außerhalb von "Abstand für Mega-Biom-Inseln" (Mod-Einstellung) wechselt
  -- ABON von den kompakten inneren Inseln auf ein größeres Zellenraster,
  -- damit im Endgame riesige Biom-Inseln für Mega-Außenposten entstehen.
  -- --------------------------------------------------------------------------

  -- Multiplikator für den Abstand zwischen den Zentren der Mega-Biom-Inseln.
  -- Formel: mega_scale = biome_scale * mega_scale_factor
  -- Beispiel: Bei biome_scale = 1000 und Faktor 2 -> alle 2000 Tiles ein Rasterplatz.
  -- Warnung: Werte >= 3 ergeben sehr wenige Mega-Zellen pro Kartenbereich, wodurch
  --          einzelne Biome durch Zufall zu selten oder gar nicht erscheinen können.
  mega_scale_factor = 2,

  -- Basisradius einer Mega-Biom-Insel als Anteil von mega_scale.
  -- Beispiel: 0.31 * 2000 = 620 Tiles Radius (~1240 Tiles Durchmesser).
  -- Sinnvoller Bereich: 0.20 bis 0.34.
  mega_base_radius_ratio = 0.31,

  -- Maximalradius einer Mega-Biom-Insel im 7-Hex-Zellen-Super-Zellen-Modus
  -- (als Anteil von mega_scale). Werte > 0.50 erlauben es benachbarten
  -- Mega-Biom-Inseln derselben Art, über ihre Zellgrenzen hinweg nahtlos zu
  -- großen zusammenhängenden „Super-Zellen“ zu verschmelzen.
  -- Beispiel: 0.70 * 2000 = max. 1400 Tiles Radius (~2800 Tiles Durchmesser je Zelle).
  -- Sinnvoller Bereich: 0.36 (isoliert) bis 0.75.
  -- Warnung: Werte > 0.75 können über das 7-Hex-Zellen-Fenster hinausragen und
  --          gerade Schnittkanten erzeugen!
  supercell_max_radius_ratio = 0.70,

  -- Anteil der Mega-Zellen, die leer (= reines Nauvis) bleiben, relativ zur
  -- normalen Nauvis-Quote im Innenbereich.
  -- Beispiel: Bei "Anteil fremder Biom-Inseln = 55 %" sind innen 45 % der Zellen leer.
  --           Mit Faktor 0.4 bleiben im Mega-Bereich nur 45 % * 0.4 = 18 % leer
  --           (= 82 % der Mega-Zellen tragen tatsächlich eine Mega-Biom-Insel).
  -- 0.0 = jede Mega-Zelle bekommt eine Insel, 1.0 = gleiche Dichte wie innen.
  mega_nauvis_share_factor = 0.4,


  -- --------------------------------------------------------------------------
  -- 3. ORGANISCHE INSEL-ANORDNUNG (GEGEN SCHACHBRETT-/CITYBLOCK-OPTIK)
  -- --------------------------------------------------------------------------
  -- Weil ABON pro Zelle entscheidet (damit keine Biom-Insel je durchgesägt
  -- wird), sähen die Inseln ohne Gegenmaßnahmen wie ein gerades Schachbrett
  -- aus. Diese Werte brechen die Optik auf – ohne Inseln abzuschneiden.
  -- --------------------------------------------------------------------------

  -- Drehwinkel des gesamten Zellenrasters in Grad (gegen waagerechte/senkrechte Gassen).
  -- Die 4 Himmelsrichtungen (N=Aquilo, S=Vulcanus, W=Fulgora, O=Gleba) bleiben dabei
  -- exakt auf N/S/W/O ausgerichtet!
  -- Sinnvoller Bereich: 0 (nicht gedreht) bis 44. Empfohlen: 23 bis 37.
  raster_rotation_deg = 31,

  -- Maximale zufällige Verschiebung des Mittelpunkts innerhalb einer Zelle
  -- (als Anteil der Zellengröße in jede Richtung).
  -- Beispiel innen: 0.17 * 1000 = bis zu ±170 Tiles aus der Zellmitte verschoben.
  -- Beispiel mega:  0.12 * 2000 = bis zu ±240 Tiles aus der Zellmitte verschoben.
  -- Warnung: Größere Werte = weniger Raster-Optik, aber die Insel darf nicht an die
  --          Zellgrenze stoßen. Regel: max_radius_ratio + jitter <= 0.49
  --          (innen liegt max_radius_ratio fest bei 0.29 -> inner_jitter <= 0.20).
  inner_jitter = 0.17,
  mega_jitter = 0.12,

  -- Wellenlänge der unregelmäßigen Buchten/Halbinseln entlang der Außenkante
  -- jeder Biom-Insel (als Anteil der jeweiligen Zellengröße).
  -- Beispiel innen: 0.25 * 1000 = große Buchten im Abstand von ca. 250 Tiles.
  -- Kleiner Wert (z. B. 0.10) = viele kleine Zacken; großer Wert (0.40) = sanfte Kurven.
  inner_warp_scale_ratio = 0.25,
  mega_warp_scale_ratio = 0.26,

  -- Ausprägung/Tiefe der Buchten und Halbinseln entlang der Außenkante
  -- (als Anteil der jeweiligen Zellengröße).
  -- Beispiel innen: 0.09 * 1000 = Rand schwingt bis ca. ±90 Tiles nach innen/außen.
  -- 0.0 = glatte, geometrische Kreise/Ovale.
  -- Warnung: Werte > 0.14 können dazu führen, dass einzelne Ausbuchtungen die
  --          Zellgrenze erreichen und dort gerade abgeschnitten werden.
  inner_warp_amp_ratio = 0.09,
  mega_warp_amp_ratio = 0.10,

  -- Verzahnung der 45°-Grenzen zwischen den 4 Himmelsrichtungen (z. B. zwischen
  -- Aquilo im Norden und Fulgora im Westen).
  -- Die Verschiebung wird NUR am Mittelpunkt jeder Insel geprüft – deshalb
  -- wird keine Insel zerschnitten, aber die Nachbar-Biome mischen sich entlang
  -- der Diagonalen organisch statt entlang einer geraden Linie.
  --   quadrant_warp_scale_ratio: Größe der Verzahnungswellen (Anteil von mega_scale)
  --   quadrant_warp_amp_ratio:   Stärke der Verzahnung in Tiles (Anteil von mega_scale)
  --                              Beispiel: 0.55 * 2000 = ±1100 Tiles organische Verzahnung.
  --                              0.0 = strikte, gerade 45°-Grenze.
  quadrant_warp_scale_ratio = 0.9,
  quadrant_warp_amp_ratio = 0.55,


  -- --------------------------------------------------------------------------
  -- 4. DEMOLISHER-TERRITORIEN (VULCANUS)
  -- --------------------------------------------------------------------------

  -- Größe des Sub-Rasters für die Unterteilung großer Mega-Vulcanus-Biom-Inseln
  -- (innere Vulcanus-Inseln erhalten immer genau 1 geschlossenes Territorium).
  -- Formel: demolisher_grid = max(256, biome_scale * demolisher_grid_factor)
  -- Beispiel: 1000 * 0.768 = 768 Tiles (entspricht exakt Vanillas 2 * 384 = 768 Tiles).
  -- Kleinerer Wert = mehr Demolisher pro Mega-Insel; größerer Wert = weniger, aber größere Reviere.
  demolisher_grid_factor = 0.768,

  -- Mindestgröße eines eigenständigen Demolisher-Territoriums in Chunks (32x32 Tiles).
  -- Standard: 4 Chunks (verhindert alberne 1-Chunk-Territorien, lässt aber selbst kompakte
  -- Test-Inseln bei Startgebiet = 25 % noch Demolisher spawnen).
  -- Sinnvoller Bereich: 4 bis 10 (Vanilla-Vulcanus nutzt 10).
  -- Hinweis: Sollten durch das Mega-Sub-Raster kleinere Rand-Zwickel mit Lava entstehen,
  -- werden sie zur Laufzeit automatisch an das Nachbar-Territorium angeschlossen.
  demolisher_min_territory_size = 4,

  -- Sicherheitsabstand in echten Welt-Tiles innerhalb einer Vulcanus-Biom-Insel,
  -- bevor offene Lava (lava / lava-hot) spawnen darf (der äußere Saum bleibt normaler Vulcanus-Fels).
  -- Beispiel: Standard 24 Tiles (> 22,63 Tiles halbe Chunk-Diagonale) verhindert zuverlässig,
  -- dass Lava an der Küste auf Chunks liegt, deren Mitte außerhalb endet.
  -- 0 = Lava bis an die äußerste Vulcanus-Grenze erlaubt (Schutz läuft dann allein über +23 Territorium-Saum
  -- und control.lua). Warnung: Werte > 48 verkleinern Lava-Flächen auf kleinen 17%-/25%-Inseln stark.
  vulcanus_lava_border_margin = 24,


  -- --------------------------------------------------------------------------
  -- 5. SCHUTZ- & GAMEPLAY-REGELN
  -- --------------------------------------------------------------------------

  -- true  = Der eingestellte Erz-Sicherheitsabstand (nr-ore-border-margin) gilt
  --         auch für Nauvis-Ressourcen (Eisen, Kupfer, Kohle, Stein, Uran, Öl),
  --         sodass keine Nauvis-Erzfelder von fremden Biom-Inseln angeschnitten werden.
  --         (Das Nauvis-Startgebiet selbst bleibt immer unberührt.)
  -- false = Sicherheitsabstand gilt nur für fremde Ressourcen (Kalzit, Wolfram, usw.).
  protect_nauvis_ores = true,

  -- true  = Setzt collision_mask.layers.player = true auf die 4 Ölmeer-Tiles
  --         (Fulgora) und die 2 Ammoniakmeer-Tiles (Aquilo). Damit können Spieler,
  --         Beißer, Autos und Panzer nicht mehr einfach darüber laufen/fahren.
  --         Fundamente, Eisplattformen, Offshore-Pumpen und Schienenstützen
  --         funktionieren weiter normal. Gleba-Sümpfe bleiben begeh-/befahrbar.
  -- false = Originales Vanilla-Verhalten (Öl-/Ammoniakmeer bleibt überquerbar).
  block_oil_and_ammoniacal_oceans = true,


  -- --------------------------------------------------------------------------
  -- 6. RESSOURCEN-GARANTIE (FALLBACK-OVERRIDE)
  -- --------------------------------------------------------------------------
  -- Verhindert bei extremen Karteneinstellungen (z. B. 25 % Häufigkeit) oder
  -- ungünstigen Seeds, dass zwingend benötigte Planeten-Ressourcen (Wolframerz,
  -- Kalzit, Schwefelsäure-Geysir, Schrott, Lithium-Sole, Fluor-Schlot) komplett
  -- ausbleiben.
  --
  -- Arbeitsweise (nur auf "nauvis" und nur in neu generierten, unaufgedeckten Chunks):
  --   1) Bleibt für jede Ressource INAKTIV, bis alle Voraussetzungen ihrer
  --      Einstiegs-Technologie erforscht wurden.
  --   2) Bleibt INAKTIV, solange mindestens ein Vorkommen auf der Karte existiert
  --      (bei festen Erzen > 0 Tiles; bei unendlichen Schloten mindestens eine
  --      Quelle oberhalb von minimum_resource_amount).
  --   3) Erst wenn 0 aktive Vorkommen existieren, zählt ABON neu generierte
  --      Festland-Chunks des Heimat-Bioms. Nach Erreichen des Schwellwerts wird
  --      genau 1 kleines Mindestvorkommen platziert und das Override sofort
  --      wieder deaktiviert, bis auch dieses vollständig abgebaut/leergesaugt ist.
  --   4) Bewusst im Kartengenerator abgeschaltete Ressourcen (size = 0) werden
  --      niemals erzwungen.
  -- --------------------------------------------------------------------------

  -- true  = Ressourcen-Garantie aktiv.
  -- false = Komplett deaktiviert (reine Standard-Weltgenerierung).
  enable_resource_fallback = true,

  -- Anzahl neu generierter, unaufgedeckter Festland-Chunks des jeweiligen
  -- Heimat-Bioms ohne natürlichen Fund (bei Bestand = 0), bevor ein kleines
  -- Fallback-Vorkommen erzeugt wird.
  -- Beispiel: 40 Chunks entsprechen ca. 40 * 1024 = ~41.000 Tiles Festland.
  -- Sinnvoller Bereich: 15 (schnelle Hilfe) bis 100 (lange Suche erforderlich).
  resource_fallback_chunk_threshold = 40,

  -- Radius in Tiles für kleine Fallback-Erzfelder (tungsten-ore, calcite, scrap).
  -- Beispiel: Radius 5 ergibt ein rundes Feld von ca. 75–85 Erz-Tiles.
  -- Sinnvoller Bereich: 3 bis 9 (Werte > 10 können an Chunk-Ränder stoßen).
  resource_fallback_ore_radius = 5,

  -- Basis-Menge pro Erz-Tile bei Karten-Ergiebigkeit (richness) = 1.0.
  -- Beispiel: 2500 * ~80 Tiles = ~200.000 Erz insgesamt (skaliert mit richness).
  -- Sinnvoller Bereich: 1000 bis 10000.
  resource_fallback_ore_amount = 2500,

  -- Anzahl der erzeugten Flüssigkeits-Schlote pro Fallback-Gruppe
  -- (sulfuric-acid-geyser, lithium-brine, fluorine-vent).
  -- Beispiel: 2 Schlote mit genügend Abstand für Pumpen.
  -- Sinnvoller Bereich: 1 bis 4.
  resource_fallback_vent_count = 2,

  -- Basis-Menge pro Fallback-Schlot bei Karten-Ergiebigkeit (richness) = 1.0.
  -- Wird automatisch auf mindestens 2x minimum_resource_amount angehoben, damit
  -- neue Quellen zuverlässig über dem Unendlich-Minimum starten.
  -- Beispiel: 150000 entspricht bei Standard-Schloten rund 50 % Ausbeute.
  -- Sinnvoller Bereich: 100000 bis 600000.
  resource_fallback_vent_amount = 150000,
}