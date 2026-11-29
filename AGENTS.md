# RoadDial repository workflow

This private GitHub repository is the default source repository for RoadDial iOS and the macOS signing renewal helper. For requested iterations, make and test changes in this checkout, commit the scoped change, and push it to the established private `origin`. Verify the remote commit. Do not force-push or publish the repository or any build artifacts.

Do not commit signing certificates, provisioning profiles, vehicle keys, private identifiers, device configuration, or local signing/installation logs. Follow `RoadDial/AGENTS.md` for preserving the read-only Tesla key during iPhone upgrades. A source push is not an iPhone install, a signing-identity change, or an App Store release.
