// Maps strategy (§11.4): Google Maps SDK (google_maps_flutter) with
// `--dart-define=GOOGLE_MAPS_API_KEY=` at build time (Android manifest +
// iOS AppDelegate pick it up from the standard plugin setup).
//
// Mapbox fallback (documented, not wired): if Google SDK terms/cost block launch,
// swap `GoogleMap` usages for `flutter_map` + Mapbox raster tiles
// (`https://api.mapbox.com/styles/v1/{id}/tiles/{z}/{x}/{y}?access_token=`),
// keeping the same approx-pin contract (server-rounded ~1km grid, never exact
// pre-booking). No backend change needed — the same approx_lat/approx_lng feed
// both renderers.
const String kMapsProvider = 'google';
const String kMapsFallback = 'mapbox-documented';
