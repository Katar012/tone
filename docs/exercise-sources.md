# Exercise sources

The app ships an offline snapshot of the [wger exerciseinfo API](https://wger.de/api/v2/exerciseinfo/) with **242** entries that have at least one verified image or video reference. There are **77** entries with attributed MP4 references and **201** entries with attributed still-image references; 36 entries have both. Exercises without API media are excluded. The categories and available English or Spanish names are searchable offline. If a translation is missing, the catalog shows the available name. It does not require an API key. Refresh the snapshot at development time with `python3 tools/sync_wger_catalog.py`. wger source links are available in exercise details.

The catalog indexes media with asset-level license metadata and a credited author. wger's media for a named exercise represents that entry’s standard movement. Do not automatically substitute it for a distinct home variant in the bundled training plan. The two individually vetted videos also check a pinned SHA-256. External workbook hosts may restrict automated access.

Media transfers are explicit, limited by origin, MIME type and file size, and written atomically to the local cache. Streaming is not required for a cached video. Users can clear or limit the cache from Settings.

The snapshot retains each included description’s author and license. Media attribution is shown by the preview. See [third-party notices](../THIRD_PARTY_NOTICES.md).
