// Generated from design/mockups/data.js (window.CONNECTIONS, window.GOOGLE_GUIDE): the same words and steps as the web.
import 'ai_common.dart';

class Conn {
  const Conn({required this.id, required this.group, required this.name, required this.logo, required this.desc, required this.price, required this.limit, required this.auth, this.tool, this.url, this.note, this.risk, this.steps = const []});
  final String id, group, name, logo, desc, price, limit, auth;
  final String? tool, url, note, risk;
  final List<GuideStep> steps;
}

const googleRobotSteps = <GuideStep>[
  GuideStep('Create a project, or pick yours at the top of the page.', title: 'Create a project', url: 'https://console.cloud.google.com/projectcreate', link: 'Open Google Cloud Console', logo: 'Google Cloud Console'),
  GuideStep('Open the link and confirm: it turns on Google Search Console API, Google Analytics Data API and Google Analytics Admin API.', title: 'Turn on the APIs', url: 'https://console.cloud.google.com/flows/enableapi?apiid=searchconsole.googleapis.com,analyticsdata.googleapis.com,analyticsadmin.googleapis.com', link: 'Turn on the three APIs'),
  GuideStep('Press Create service account. In Service account name, type any name, such as seo-tool. Leave the rest as is and press Create and close.', title: 'Create the robot', url: 'https://console.cloud.google.com/iam-admin/serviceaccounts', link: 'Service accounts'),
  GuideStep('Click the robot\'s email, open Keys, then press Add key, Create new key, JSON, Create. Keep the file safe: it downloads only once.', title: 'Download its key'),
  GuideStep('Open the file in a text editor and paste all of it below. The app then shows the robot\'s email for the next two steps.', title: 'Paste the key'),
  GuideStep('Settings → Users and permissions → Add user. Paste the robot\'s email, choose Restricted. Repeat for each site.', title: 'Search Console access', url: 'https://search.google.com/search-console/users', link: 'Open Search Console', logo: 'Search Console'),
  GuideStep('Admin → Property access management. Add the same email as Viewer. Repeat for each property.', title: 'Google Analytics access', url: 'https://analytics.google.com/', link: 'Open Google Analytics', logo: 'Google Analytics'),
];
const googleRobotNote = 'Google refuses the key? Your organisation blocks robot keys: use OAuth keys.';
const googleOauthSteps = <GuideStep>[
  GuideStep('Create a project, or pick yours at the top of the page.', title: 'Create a project', url: 'https://console.cloud.google.com/projectcreate', link: 'Open Google Cloud Console', logo: 'Google Cloud Console'),
  GuideStep('Open the link and confirm: it turns on Google Search Console API, Google Analytics Data API and Google Analytics Admin API.', title: 'Turn on the APIs', url: 'https://console.cloud.google.com/flows/enableapi?apiid=searchconsole.googleapis.com,analyticsdata.googleapis.com,analyticsadmin.googleapis.com', link: 'Turn on the three APIs'),
  GuideStep('Set up the consent screen, then set publishing status to In production (Testing stops the token after 7 days).', title: 'Consent screen', url: 'https://console.cloud.google.com/auth/audience', link: 'Audience'),
  GuideStep('Create a client of type Web application. Under Authorized redirect URIs, add this address. Copy its client ID and secret below.', title: 'Create the client', code: 'https://developers.google.com/oauthplayground', url: 'https://console.cloud.google.com/auth/clients', link: 'Clients'),
  GuideStep('Click the gear, tick Use your own OAuth credentials, and paste the client ID and secret.', title: 'Open the Playground', url: 'https://developers.google.com/oauthplayground', link: 'Open the Playground'),
  GuideStep('Step 1: paste these scopes, press Authorize APIs, and sign in with an account that sees the site\'s data. Unverified app warning? It\'s yours: choose Advanced and carry on.', title: 'Sign in', code: 'https://www.googleapis.com/auth/webmasters.readonly https://www.googleapis.com/auth/analytics.readonly'),
  GuideStep('Step 2: press Exchange authorization code for tokens, then copy the refresh token below.', title: 'Copy the refresh token'),
];
const googleOauthNote = 'A refresh token also stops after 6 months unused, or if access is removed. Then repeat the last three steps.';

const connections = <Conn>[
  Conn(id: 'google', group: 'site', name: 'Google: Search Console and GA4', logo: 'google', desc: 'Clicks, positions, visits, conversions, backlink traffic', price: 'Free', limit: '50,000 rows a day', auth: 'google', url: 'https://console.cloud.google.com/', steps: [

  ]),
  Conn(id: 'clarity', group: 'site', name: 'Microsoft Clarity', logo: 'clarity', desc: 'Sessions, scroll depth, rage clicks, referrers', price: 'Free', limit: '10 requests per project a day', auth: 'per-site', url: 'https://clarity.microsoft.com/', steps: [
    GuideStep('Sign in and open your site\'s project. You must be its admin.', title: 'Open the project', url: 'https://clarity.microsoft.com/projects', link: 'Open Clarity', logo: 'Clarity'),
    GuideStep('Settings → Data Export → Generate new API token. Name it with 4 to 32 characters, no spaces, such as seo-tool.', title: 'Create a token'),
    GuideStep('Copy it now: it shows only once.', title: 'Copy the token'),
    GuideStep('Paste it beside its site above, press Save, and repeat for each site. The first pull shows if it works (Test would spend 1 of 10 daily requests).', title: 'Paste it here'),
  ]),
  Conn(id: 'bing', group: 'site', name: 'Bing Webmaster', logo: 'bing', desc: 'Average position on Bing, clicks, inbound links', price: 'No price listed', limit: 'No limit published', auth: 'key', url: 'https://www.bing.com/webmasters/', steps: [
    GuideStep('Sign in with a Microsoft, Google or Facebook account.', title: 'Sign in', url: 'https://www.bing.com/webmasters/', link: 'Open Bing Webmaster Tools', logo: 'Bing'),
    GuideStep('Add and verify your site if it isn\'t there. Already in Search Console? Import it from there.', title: 'Add your website'),
    GuideStep('Settings (top right) → API Access. Accept the terms the first time, then press API Key and Generate API Key. One key covers all your verified sites.', title: 'Create the key'),
    GuideStep('Paste it above and press Test.', title: 'Paste it here'),
  ]),
  Conn(id: 'yandex', group: 'site', name: 'Yandex Webmaster', logo: 'yandex', desc: 'Average position on Yandex, shows and clicks', price: 'No price listed', limit: '500 queries per call', auth: 'key', url: 'https://webmaster.yandex.com/', steps: [
    GuideStep('Sign in, then add and verify your site.', title: 'Add your website', url: 'https://webmaster.yandex.com/', link: 'Open Yandex Webmaster', logo: 'Yandex'),
    GuideStep('Type any name, choose Web services as the platform, and add this Redirect URI:', title: 'Create an app', code: 'https://oauth.yandex.ru/verification_code', url: 'https://oauth.yandex.ru/client/new', link: 'App page'),
    GuideStep('Under data access, add webmaster:hostinfo and webmaster:verify. Then create the app and copy its ClientID.', title: 'Choose its access'),
    GuideStep('Replace YOUR_CLIENT_ID in this address with your ClientID and open it. Allow access, then copy the token shown.', title: 'Get the token', code: 'https://oauth.yandex.ru/authorize?response_type=token&client_id=YOUR_CLIENT_ID'),
    GuideStep('Paste it above and press Test. The token lasts 6 months; then repeat step 4.', title: 'Paste it here'),
  ]),
  Conn(id: 'pagespeed', group: 'site', name: 'PageSpeed Insights', logo: 'pagespeed', desc: 'Lighthouse scores and Core Web Vitals', price: 'Free', limit: '25,000 a day', auth: 'key', url: 'https://console.cloud.google.com/', steps: [
    GuideStep('Select your project at the top and press Enable (the Search Console one is fine).', title: 'Turn on the API', url: 'https://console.cloud.google.com/apis/library/pagespeedonline.googleapis.com', link: 'Open the PageSpeed Insights API', logo: 'PageSpeed Insights'),
    GuideStep('In Credentials, press Create credentials → API key, and copy it.', title: 'Create the key', url: 'https://console.cloud.google.com/apis/credentials', link: 'Credentials'),
    GuideStep('Optional, but safer: edit the key, and under API restrictions choose Restrict key, then PageSpeed Insights API.', title: 'Limit the key'),
    GuideStep('Paste it above and press Test.', title: 'Paste it here'),
  ]),
  Conn(id: 'openpagerank', group: 'site', name: 'Open PageRank', logo: 'openpagerank', desc: 'Authority score for any domain', price: 'Free plan', limit: '30,000 domains a month', auth: 'key', url: 'https://keywordseverywhere.com/openpagerank', steps: [
    GuideStep('Sign in, or create a free account (no card needed).', title: 'Sign in', url: 'https://keywordseverywhere.com/account/sign-in', link: 'Keywords Everywhere'),
    GuideStep('Create your key and copy it.', title: 'Create the key', url: 'https://keywordseverywhere.com/account/openpagerank', link: 'Key page'),
    GuideStep('Paste it above and press Test.', title: 'Paste it here'),
  ]),
  Conn(id: 'brightdata', group: 'serp', name: 'Bright Data', logo: 'Bright Data', desc: 'Checks rankings on Google, DuckDuckGo, Bing and Yandex', price: 'Free', limit: '5,000 credits a month, then \$1.50 per 1,000', auth: 'key+zone', tool: 'Bright Data', url: 'https://brightdata.com/', steps: [
    GuideStep('Create a free account. No card needed.', title: 'Create an account', url: 'https://brightdata.com/', link: 'Bright Data'),
    GuideStep('Left menu → Web Access API → Create an API. Choose SERP API, press Continue, type a name such as serp_api1 (can\'t be renamed), and press Add API.', title: 'Create the SERP API', url: 'https://brightdata.com/cp/', link: 'Console'),
    GuideStep('On its Overview tab, copy the zone name and API key. More keys: Account settings.', title: 'Copy its details'),
    GuideStep('Paste the key and zone name above and press Save. Your first Refresh shows if they work (Test would use a credit).', title: 'Paste it here'),
  ]),
  Conn(id: 'serpapi', group: 'serp', name: 'SerpApi', logo: 'SerpApi', desc: 'Checks rankings on Google with AI Overview, DuckDuckGo, Bing and Yandex', price: 'Free', limit: '250 a month, at most 50 an hour, then \$25 a month', auth: 'key', tool: 'SerpApi', url: 'https://serpapi.com/manage-api-key', steps: [
    GuideStep('Sign in, or create a free account.', title: 'Create an account', url: 'https://serpapi.com/users/sign_up', link: 'Open SerpApi', logo: 'SerpApi'),
    GuideStep('Copy your API key.', title: 'Copy the key', url: 'https://serpapi.com/manage-api-key', link: 'Key page'),
    GuideStep('Paste it above and press Save, then reopen this panel and press Test (free).', title: 'Paste it here'),
  ]),
  Conn(id: 'hasdata', group: 'serp', name: 'HasData', logo: 'HasData', desc: 'Checks rankings on Google, DuckDuckGo and Bing', price: 'Free', limit: '1,000 credits a month, including 100 Google searches', auth: 'key', tool: 'HasData', url: 'https://hasdata.com/', steps: [
    GuideStep('Create a free account.', title: 'Create an account', url: 'https://app.hasdata.com/sign-up', link: 'Open HasData', logo: 'HasData'),
    GuideStep('Copy your API key from account settings.', title: 'Copy the key'),
    GuideStep('Paste it above and press Save. Your first Refresh shows if it works (Test would use a credit).', title: 'Paste it here'),
  ]),
  Conn(id: 'searlo', group: 'serp', name: 'Searlo', logo: 'Searlo', desc: 'Checks rankings on Google with AI Overview', price: 'Free', limit: '3,000 credits once, valid 1 year', auth: 'key', tool: 'Searlo', url: 'https://searlo.tech/', steps: [
    GuideStep('Press Start free and sign up. No card needed.', title: 'Create an account', url: 'https://dashboard.searlo.tech/auth', link: 'Open Searlo', logo: 'Searlo'),
    GuideStep('In API keys, copy your key, or press new key if there\'s none.', title: 'Copy the key'),
    GuideStep('Paste it above and press Save. Your first Refresh shows if it works (Test would use a credit).', title: 'Paste it here'),
  ]),
  Conn(id: 'semscraper-serp', group: 'serp', name: 'Semscraper', logo: 'semscraper', desc: 'Checks rankings on Google with AI Overview', price: 'Paid', limit: '€0.30 per 1,000; the first 1,000 free', auth: 'app', tool: 'Semscraper', url: 'https://www.semscraper.com/en/pricing', steps: [
    GuideStep('Paste the key under Extras → Semscraper. What AI says uses the same key.', title: 'Save its key once'),
    GuideStep('Tick Allow paid use above. Every Refresh shows its price in euros before anything is spent.', title: 'Switch on paid use'),
  ]),
  Conn(id: 'ddg', group: 'serp', name: 'DuckDuckGo direct', logo: 'DuckDuckGo direct', desc: 'DuckDuckGo only; breaks if its page changes', price: 'Free', limit: 'No credits', auth: 'none', tool: 'DuckDuckGo direct', steps: [
    GuideStep('Nothing to connect.'),
  ]),
  Conn(id: 'searxng', group: 'serp', name: 'SearXNG', logo: 'SearXNG', desc: 'Free backup for Bing and Yandex', price: 'Free', limit: 'No credits', auth: 'url', tool: 'SearXNG', url: 'https://docs.searxng.org/', steps: [
    GuideStep('Needs your own SearXNG server with JSON output on; the app doesn\'t install one. No server? Leave this off: Bright Data and SerpApi cover Bing and Yandex too.', title: 'Server needed'),
    GuideStep('Paste its address above (such as https://search.example.com) and press Save, then reopen this panel and press Test.', title: 'Paste it here'),
  ]),
  Conn(id: 'browser', group: 'serp', name: 'Browser on this Mac', logo: 'Browser on this Mac', desc: 'Backup for Google, Bing, Yandex. This Mac only, never the live site', price: 'Free', limit: 'No credits, safe volume unknown', auth: 'browser', tool: 'Browser on this Mac', note: 'Not built yet.', risk: 'Search engines generally forbid automated searches, and overuse brings captchas to your whole connection. Keep it as a backup.', steps: [
    GuideStep('Set this Mac\'s country above, once.'),
    GuideStep('On Keywords, press Refresh → Choose tools, and tick Browser on this Mac.'),
    GuideStep('A real browser on this Mac reads the results, one keyword at a time, spaced out.'),
    GuideStep('Stops at the first captcha that won\'t clear. Never solves captchas or changes IP.'),
  ]),
  Conn(id: 'moz', group: 'extra', name: 'Moz', logo: 'moz', desc: 'Domain Authority and link counts for important domains', price: 'Free', limit: '50 rows a month, then \$20 a month', auth: 'key', url: 'https://moz.com/products/api', steps: [
    GuideStep('Press Sign up, or log in.', title: 'Create an account', url: 'https://moz.com/products/api', link: 'Open the Moz API page', logo: 'Moz'),
    GuideStep('Press Access my key and copy an API token.', title: 'Copy your token', url: 'https://moz.com/products/api/keys', link: 'Key page'),
    GuideStep('Paste it above and press Save. Its first use shows if it works (Test can\'t check it).', title: 'Paste it here'),
  ]),
  Conn(id: 'ahrefs', group: 'extra', name: 'Ahrefs', logo: 'ahrefs', desc: 'Monthly Google traffic of sites linking to you', price: 'Paid', limit: 'About 50 units per site a month', auth: 'key', url: 'https://app.ahrefs.com/account/api-keys', note: 'Off without a key. Adds the Site traffic column on Backlinks. At most 200 sites a month, about 10,000 units.', steps: [
    GuideStep('Needs a plan with API units. Your plan page shows how many.', title: 'Check your plan', url: 'https://app.ahrefs.com/account/limits-and-usage', link: 'Your limits'),
    GuideStep('In API keys, press Create API key and copy it.', title: 'Create a key', url: 'https://app.ahrefs.com/account/api-keys', link: 'API keys'),
    GuideStep('Paste it above and press Save. Test uses no units.', title: 'Paste it here'),
  ]),
  Conn(id: 'anthropic', group: 'extra', name: 'Anthropic', logo: 'anthropic', desc: 'Claude for Search insights: explanations, titles, briefs, FAQs', price: 'A few cents per answer', limit: 'Monthly cap: Settings → AI', auth: 'key', url: 'https://platform.claude.com/settings/keys', note: 'Off without a key. Only sites set to Claude under AI use it.', risk: 'Sends the insight\'s numbers, title and headings to Anthropic. Leads are never sent.', steps: [
    GuideStep('Create an account and add a little credit.', title: 'Create an account', url: 'https://platform.claude.com/', link: 'Open the Claude Console', logo: 'Claude'),
    GuideStep('In API keys, create a key. Optional: a spending limit on its workspace.', title: 'Create the key', url: 'https://platform.claude.com/settings/keys', link: 'API keys'),
    GuideStep('Paste it, press Test (free), then Save. Then pick Claude for a site under AI.', title: 'Paste it here'),
  ]),
  Conn(id: 'openrouter', group: 'extra', name: 'OpenRouter', logo: 'openrouter', desc: 'Summarises competitors\' changes', price: 'Free', limit: '50 requests a day, 20 a minute', auth: 'key', url: 'https://openrouter.ai/keys', note: 'Off without a key. Only a click spends a request; answers are kept.', risk: 'Free models may keep what they\'re sent. Leads are never sent.', steps: [
    GuideStep('Create a free account. No card needed.', title: 'Create an account', url: 'https://openrouter.ai/', link: 'Open OpenRouter', logo: 'OpenRouter'),
    GuideStep('Open Keys and create a key. To be safe, set its credit limit to 0.', title: 'Create the key', url: 'https://openrouter.ai/keys', link: 'Keys'),
    GuideStep('Paste it, press Test, then Save. Competitors\' changes then show Summarise with AI.', title: 'Paste it here'),
  ]),
  Conn(id: 'firecrawl', group: 'extra', name: 'Firecrawl', logo: 'firecrawl', desc: 'Reads competitor sites the app can\'t read', price: 'Free, then from \$16/month', limit: '1 credit per page read or list', auth: 'key', url: 'https://www.firecrawl.dev/app/api-keys', note: 'Off without a key. Runs only when you say so, at most 50 pages a click.', risk: 'Sends competitor page addresses to Firecrawl. Nothing about your sites or leads.', steps: [
    GuideStep('Create a free account. Monthly credits, no card needed.', title: 'Create an account', url: 'https://www.firecrawl.dev/signin', link: 'Open Firecrawl', logo: 'Firecrawl'),
    GuideStep('In API Keys, copy your key (it starts with fc-).', title: 'Copy the key', url: 'https://www.firecrawl.dev/app/api-keys', link: 'API Keys'),
    GuideStep('Paste it, press Test (free, shows credits), then Save.', title: 'Paste it here'),
  ]),
  Conn(id: 'brightdata_ai', group: 'extra', name: 'Bright Data AI scrapers', logo: 'Bright Data', desc: 'Asks ChatGPT, Perplexity, Gemini and Google AI Mode what they say about you', price: '\$1.50 per 1,000 answers', limit: '5,000 free answers a month', auth: 'key', url: 'https://brightdata.com/cp/setting/users', note: 'Optional: without it, the key saved for Bright Data search is used. Only AI search → What AI says uses it, on a click, after showing the price.', risk: 'Sends your questions to Bright Data. Nothing about your leads.', steps: [
    GuideStep('Sign in to Bright Data, or create an account.', title: 'Open your account', url: 'https://brightdata.com/', link: 'Open Bright Data', logo: 'Bright Data'),
    GuideStep('In Account settings → API keys, copy a key. The search zone isn\'t needed here.', title: 'Copy the API key', url: 'https://brightdata.com/cp/setting/users', link: 'API keys'),
    GuideStep('Paste it above and press Save. Its first use shows if it works (Test can\'t check it for free).', title: 'Paste it here'),
  ]),
  Conn(id: 'semscraper', group: 'extra', name: 'Semscraper', logo: 'semscraper', desc: 'Reads Google\'s AI Overviews for What AI says', price: '€0.30 per 1,000 searches', limit: '1,000 free searches at sign-up', auth: 'key', url: 'https://www.semscraper.com/en/documentation', note: 'Only AI search → What AI says uses it, on a click, after showing the price.', risk: 'Sends your questions to Semscraper. Nothing about your leads.', steps: [
    GuideStep('Create an account. Prepaid, no subscription.', title: 'Create an account', url: 'https://www.semscraper.com/', link: 'Open Semscraper', logo: 'Semscraper'),
    GuideStep('Copy your API key from your account page.', title: 'Copy the key', url: 'https://www.semscraper.com/en/documentation', link: 'Documentation'),
    GuideStep('Paste it, press Test (free, shows your balance), then Save.', title: 'Paste it here'),
  ]),
  Conn(id: 'cloudflare', group: 'extra', name: 'Cloudflare Radar', logo: 'cloudflare', desc: 'Domain popularity bucket', price: 'No price listed', limit: '1,200 requests per 5 minutes', auth: 'key', url: 'https://dash.cloudflare.com/profile/api-tokens', steps: [
    GuideStep('Sign up free with your email. No need to move a site to Cloudflare.', title: 'Create an account', url: 'https://dash.cloudflare.com/sign-up', link: 'Open Cloudflare sign-up', logo: 'Cloudflare'),
    GuideStep('My Profile → API Tokens → Create Token. Choose a custom token, not a template.', title: 'Start a token', url: 'https://dash.cloudflare.com/profile/api-tokens', link: 'API Tokens'),
    GuideStep('Name it, such as seo-radar. Under Permissions, choose Account → Radar → Read. Leave the rest.', title: 'Radar access'),
    GuideStep('Press Continue to summary, then Create Token. Copy it now: it shows only once.', title: 'Copy the token'),
    GuideStep('Paste it above and press Test.', title: 'Paste it here'),
  ]),
  Conn(id: 'indexnow', group: 'extra', name: 'IndexNow', logo: 'indexnow', desc: 'Tell Bing and Yandex about new pages. Not Google', price: 'No price listed', limit: '10,000 URLs per request', auth: 'key', url: 'https://www.indexnow.org/', steps: [
    GuideStep('Make up 8 to 128 letters, numbers or dashes, or let Bing\'s IndexNow page make one.', title: 'Make a key', url: 'https://www.bing.com/indexnow/getstarted', link: 'Open Bing\'s IndexNow page', logo: 'Bing'),
    GuideStep('Save only the key in a text file named after it, such as abcd1234.txt.', title: 'Make the key file'),
    GuideStep('Upload it to each site\'s main folder, so it opens at https://yoursite.com/abcd1234.txt.', title: 'Put it online'),
    GuideStep('Paste the key above and press Save. The first pages you send show if it works (Test can\'t check it).', title: 'Paste it here'),
  ]),
];

Conn? connById(String id) {
  for (final c in connections) {
    if (c.id == id) return c;
  }
  return null;
}
