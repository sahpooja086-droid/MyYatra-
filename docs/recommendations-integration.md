# US-6.3 recommendation integration

The Recommendations screen implements the saved-default, filtering, and no-match behavior from US-6.3 (FR-18 and TC-21 in the project planning workbook). It accepts two independent, optional inputs. The application does not ship a default ranked or saved preference provider.

- US-6.1 supplies a `WatchRankedRecommendations` factory. Emit entries in their original rank order. Each entry carries its catalog district and may include an HTTPS thumbnail, an inclusive estimated trip budget in whole NPR, supported seasons, and distance bands indexed by canonical starting district ID. Distance bands must be classified upstream using the agreed method and thresholds. An absent estimate, season, or origin-band pair never satisfies the matching active filter.
- US-2.3 supplies a `LoadRecommendationPreferences` loader for the current traveler. Return a `RecommendationFilters` with the saved range, origin, distance band, season, and experience when available. Return null for a traveler without saved preferences. The UI loads these defaults on entry and Reset restores them for the current screen. Filter changes are session-only and do not write the user's planning preferences.
- Existing ordered recommendation-ID inputs can still join with the district catalog. This path supplies district cards and experience filtering, with no budget, distance, or season metadata to match those filters. The app does not infer structured values from travel-detail prose.

Budget is an inclusive overlap between the traveler's requested range and the district estimate. Distinct filter dimensions intersect. Experience chips filter the supplied order in place and never re-rank results. Defaults or recommendations supplied to a signed-in screen must be scoped to that account by the upstream providers.

The Pixel 10 screenshot build used a temporary entry point and a visible FIXTURE ribbon. It read district descriptions from local demo Firestore and supplied controlled rankings, estimates, seasons, and distance bands in the temporary entry point. Those fixture values are absent from the normal app.
