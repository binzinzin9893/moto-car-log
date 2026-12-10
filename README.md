# Moto/Car Log (working title)

Offline vehicle maintenance, fuel and expense log. Flutter, bilingual
VI/EN, no account, data stays on device.

- Spec: `~/workspace/goals/broad-audience-app-launch-preparation/files/dac-ta-moto-car-log.md` (v2)
- The app starts EMPTY with onboarding. No sample/personal vehicle is
  seeded into the shipped app; the CX-5 first-year scenario exists only
  as a fictional test fixture.
- Schedule templates (`assets/data/vehicle_templates.json`) and country
  packs (`assets/data/country_packs.json`) are data, not code.
- Pending owner decisions (spec section 7): official store name,
  Free limits / Pro pricing (placeholder config, no limit enforced),
  icon/brand color, motorbike scope, template library scope, country
  expansion order.
- Build: GitHub Actions workflow `.github/workflows/build.yml`
  (iOS unsigned IPA + Android APK, analyze+test gate). Needs an empty
  GitHub repo created by hand first (fine-grained token cannot create
  repos); suggested repo name: `moto-car-log`.
