# DualMate website

The [production site](https://dualmate.fariszr.com) serves German at `/` and English at `/en`. The initial import came from [dualmate.fariszr.com](https://github.com/FarisZR/dualmate.fariszr.com/tree/2b612af6d4fa1ae3e8dce2b79f6620994cf7d6f5). See [LICENSE](LICENSE) for the website's separate terms.

Run these commands from this directory with Node.js 22.19 or newer.

- `npm ci` installs dependencies.
- `npm run dev` starts Next.js locally.
- `npm test` builds the static export in `out/` and checks both languages, metadata, crawler files, and redirects.
- `npm run deploy` publishes the tested export to Cloudflare Workers Static Assets.

The Website workflow deploys changes on `main` using the repository secret `CLOUDFLARE_API_TOKEN` with Individual Workers Editor permission for `dualmate-website` only. The custom domain is attached directly to the Worker in Cloudflare so routine deployments need no DNS permissions.

## Pull request previews

The Website workflow builds and tests changes to this directory or the workflow itself. For pull requests from this repository, it publishes a public [Cloudflare Worker Preview](https://developers.cloudflare.com/workers/previews/examples/) named `pr-<number>`. Preview responses request that search engines skip indexing. Open the Website run summary for the link. Further pushes update the same preview. Closing or merging the pull request deletes it. Forks and Dependabot run tests only.

The empty `previews` block enables named previews. Preview URLs are enabled on workers.dev while the production workers.dev endpoint stays disabled.
