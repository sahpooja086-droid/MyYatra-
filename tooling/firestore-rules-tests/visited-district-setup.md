# US-2.4 visited-district setup

On the demo emulator, a signed-in traveler opens **Set up visited districts**
from the traveler dashboard. The entry is voluntary and disappears once the
account has a completion marker. No administrator route changes are needed.
Cloud builds keep the setup entry disabled until the owner-only schema rules and
the team's onboarding and history integration are approved for release.

The setup transaction writes `users/{uid}/onboarding/visitedDistricts` with a
server `completedAt` and one `users/{uid}/visits/onboarding--{districtId}`
per selected canonical district. Each visit has `districtId`, `districtName`,
explicit `visitedAt: null`, and server `createdAt` and `updatedAt`. Skip and
empty Finish write only the marker. A completed transaction can be retried
without recreating visits. The marker and setup visits are create-only; owners
retain their existing ability to delete their own visits.

## Teammate integration

The checked-in `VisitModel` adapts the model on `origin/lok`. Reconcile that
branch's model with this version as a shared contract. Keep
`PersonalTravelService.watchVisits()` and its ordering by `visitedAt`: the
explicit null field keeps setup visits in the query. Sort or group unknown
dates deliberately if history design changes. Use the canonical district
name snapshot for the row title and show **Date unknown** for null dates.
Omit the rating display for rows without a rating. Keep dated Place visits
and their saved Place names as they are.

Lok's insights service should consume the same visit stream and count unique
canonical `districtId` values. Its existing set-based coverage calculation is
compatible with both record shapes. Keep the existing Add Visit action
available after Skip when the history route is integrated.

When the registration and onboarding routes converge, wire the existing picker
and completion service at the agreed new-traveler step. Keep existing travelers
without a marker out of forced onboarding. Emulator verification can use
fresh local Auth accounts; cloud rules deployment requires separate approval.
