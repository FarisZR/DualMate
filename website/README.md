# DualMate website

The [production site](https://dualmate.fariszr.com) serves German at `/` and English at `/en`. The initial import came from [dualmate.fariszr.com](https://github.com/FarisZR/dualmate.fariszr.com/tree/2b612af6d4fa1ae3e8dce2b79f6620994cf7d6f5). See [LICENSE](LICENSE) for the website's separate terms.

Run these commands from this directory with Node.js 22.13 or newer.

- `npm ci` installs dependencies.
- `npm run dev` starts Next.js locally.
- `npm test` builds the static export in `out/` and checks both languages, metadata, crawler files, and redirects.
- `npm run deploy` publishes the tested export to Cloudflare Workers Static Assets.

The Website workflow deploys changes on `v2` using the repository secret `CLOUDFLARE_API_TOKEN` with Individual Workers Editor permission for `dualmate-website` only. The custom domain is attached directly to the Worker in Cloudflare so routine deployments need no DNS permissions.
