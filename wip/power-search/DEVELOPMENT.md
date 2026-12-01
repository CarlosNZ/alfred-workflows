# Power Search

Developer notes for a workflow that gives live results in Alfred as you type, for many websites from one engine, so each site doesn't need its own workflow. Nothing is built yet: these notes hold the survey of what each site's search endpoint returns, and what a site definition has to be able to express.

The model is [IMDb Suggest](https://github.com/vanstrouble/imdb-suggest-alfred-workflow): a Script Filter that fetches a site's own suggestion endpoint and shows each record (title, subtitle, thumbnail), with Enter opening that record's page. Only the URL and the field names in it are specific to IMDb; the caching, thumbnail handling and messages would be the same for any site.

## Two kinds of site

- **Completions.** The site returns likely endings for what's typed ("incep" gives "inception trailer"). Enter searches the site for the chosen phrase. This is what you want from a general search engine or a shop.
- **Results.** The site returns records: a film, an article, a repository. Enter opens that record's page, and there's usually a description and an image to show.

[Searchio!](https://github.com/deanishe/alfred-searchio) already does completions for many sites, and works in Alfred 6. It doesn't do results, which is the gap this workflow fills.

### OpenSearch

Most completion endpoints use the [OpenSearch](https://github.com/dewitt/opensearch) Suggestions format, a JSON array: `[query, [completions], [descriptions], [urls]]`, where the last two are optional and often empty. One parser covers every site that uses it.

A site advertises it in its OpenSearch description, an XML file linked from its pages (`<link rel="search">`), as a `Url` of type `application/x-suggestions+json`. Many sites publish a description with only the HTML search URL (IMDb and GitHub do), so having a description doesn't mean a site has suggestions.

## Sites

Every endpoint here answers without a key or login. `{q}` is the URL-encoded query.

### Completions

| Site | Endpoint | Shape |
|---|---|---|
| Google | `https://suggestqueries.google.com/complete/search?client=firefox&q={q}` | OpenSearch array |
| YouTube | `https://suggestqueries.google.com/complete/search?client=firefox&ds=yt&q={q}` | OpenSearch array |
| DuckDuckGo | `https://duckduckgo.com/ac/?q={q}&type=list` | OpenSearch array |
| Bing | `https://api.bing.com/osjson.aspx?query={q}` | OpenSearch array |
| eBay | `https://autosug.ebay.com/autosug?kwd={q}&sId=0&fmt=osr` | OpenSearch array |
| Amazon | `https://completion.amazon.com/api/2017/suggestions?mid=ATVPDKIKX0DER&alias=aps&prefix={q}` | Object: `suggestions[].value` |
| Brave | `https://search.brave.com/api/suggest?q={q}&rich=true` | `[query, [objects]]`: each has `q`, and entities also have `name`, `desc` and `img` |

- Google's `client=chrome` returns the same completions with relevance scores and types added.
- Amazon's `mid` is the marketplace ID (`ATVPDKIKX0DER` is the US store), so it needs a setting per country.

### Results

| Site | Endpoint | Array | Title | Subtitle fields | Page URL | Image |
|---|---|---|---|---|---|---|
| Wikipedia | `https://en.wikipedia.org/w/rest.php/v1/search/title?q={q}` | `pages` | `title` | `description` | `https://en.wikipedia.org/wiki/{key}` | `thumbnail.url` (starts `//`, often null) |
| IMDb | `https://v2.sg.media-imdb.com/suggestion/{first letter of q}/{q}.json` | `d` | `l` | `s`, `y`, `q` | Built from `id` (see below) | `i.imageUrl` |
| Letterboxd | `https://api.letterboxd.com/api/v0/search?input={q}&include=FilmSearchItem` | `items` | `film.name` | `film.releaseYear`, `film.directors[].name` | `film.link` | `film.poster.sizes[0].url` |
| GitHub | `https://api.github.com/search/repositories?q={q}` | `items` | `full_name` | `description`, `stargazers_count`, `language` | `html_url` | `owner.avatar_url` |
| Stack Overflow | `https://api.stackexchange.com/2.3/search/advanced?order=desc&sort=relevance&q={q}&site=stackoverflow` | `items` | `title` | `score`, `answer_count`, `tags` | `link` | None |
| Hacker News | `https://hn.algolia.com/api/v1/search?query={q}` | `hits` | `title` | `points`, `num_comments`, `author` | `url`, or `https://news.ycombinator.com/item?id={objectID}` | None |
| Apple Music | `https://itunes.apple.com/search?term={q}&media=music&entity=album` | `results` | `collectionName` | `artistName`, `releaseDate` | `collectionViewUrl` | `artworkUrl100` |
| Mac App Store | `https://itunes.apple.com/search?term={q}&entity=macSoftware` | `results` | `trackName` | `sellerName`, `formattedPrice`, `primaryGenreName` | `trackViewUrl` | `artworkUrl60` |
| Steam | `https://store.steampowered.com/api/storesearch/?term={q}&cc=us&l=en` | `items` | `name` | `price.final` (cents), `metascore` | `https://store.steampowered.com/app/{id}/` | `tiny_image` |
| Goodreads | `https://www.goodreads.com/book/auto_complete?format=json&q={q}` | Top level | `bookTitleBare` | `author.name`, `avgRating` | `https://www.goodreads.com{bookUrl}` | `imageUrl` |
| npm | `https://registry.npmjs.org/-/v1/search?text={q}` | `objects` | `package.name` | `package.description`, `package.version` | `package.links.npm` | None |
| MDN | `https://developer.mozilla.org/api/v1/search?q={q}` | `documents` | `title` | `summary` | `https://developer.mozilla.org{mdn_url}` | None |
| Open Library | `https://openlibrary.org/search.json?q={q}&fields=key,title,author_name,first_publish_year,cover_i` | `docs` | `title` | `author_name[]`, `first_publish_year` | `https://openlibrary.org{key}` | `cover_i` (a cover ID, not a URL) |

Wiktionary answers the same endpoint as Wikipedia on its own host, as any MediaWiki site should. Docker Hub (`https://hub.docker.com/v2/search/repositories/?query={q}`) and MusicBrainz (`https://musicbrainz.org/ws/2/release-group?query={q}&fmt=json`) also return an array of records.

Notes on individual sites:

- **IMDb.** The first letter of the query is part of the URL path. Results mix kinds, told apart by `id`: `tt…` is a title (`https://www.imdb.com/title/{id}/`), `nm…` is a person (`https://www.imdb.com/name/{id}/`), and some entries are promotions whose `id` is a site path such as `/family-entertainment-guide/`. `i.imageUrl` is the full-size poster; IMDb Suggest replaces `_V1_` in it with `_V1_UY100` to get one 100 pixels high.
- **Letterboxd.** The website's own autocomplete (`letterboxd.com/s/autocompletefilm`) is behind a Cloudflare challenge. The API host answers search without a key, though the API is officially by approval only, so this may stop. Without `include=FilmSearchItem` the results mix films, members and lists, each with its own fields (`type` says which).
- **GitHub.** Unauthenticated search is limited to 10 requests a minute (`x-ratelimit-limit`).
- **Stack Overflow.** Limited to 300 requests a day per IP address without a key (`quota_remaining` in each response). Titles are HTML-entity encoded.
- **Hacker News.** `url` is null for text posts, so the item page is the fallback.
- **Apple.** Country and language are parameters (`country=`), and results default to the US store.

### Not available without credentials

- **Reddit.** `search.json` and `api/subreddit_autocomplete_v2.json` return 403 with an HTML page, for a browser user agent and a plain client alike. It needs OAuth with the user's own app credentials.
- **YouTube video results.** The Data API returns 403 without a key, so only completions are available.
- **Spotify, TMDB, Rotten Tomatoes.** 401 without a token or key.
- **PyPI.** Search returns HTML only.

## What a site definition has to express

Every site reduces to a URL template, the path to an array, and for each item a title, a subtitle, a page URL and an image. Completions are the same thing with only a title, and the page URL is the site's search URL for that title.

Plain field paths aren't enough. A definition also needs:

- **Templates that combine fields**, for a subtitle such as "2010 · Christopher Nolan" and for a URL built from an ID or key (Wikipedia, Steam, Hacker News, IMDb).
- **A base URL** for relative links (Goodreads, MDN, Open Library) and protocol-relative images (Wikipedia).
- **Array indexing and joining**, for `poster.sizes[0].url` and `directors[].name`.
- **Fallbacks** for missing fields (Hacker News `url`, Wikipedia `thumbnail`).
- **Pacing per site**: a longer typing delay and a minimum query length where requests are limited (GitHub, Stack Overflow).
- **Locale settings**: Wikipedia's language host, Amazon's marketplace, Apple's and Steam's country.

Three things in the survey can't be done by a template, and need either built-in transforms or a small adapter function per site:

- IMDb's first-letter path segment, and its page URL that depends on the kind of `id`.
- Filtering or branching on item type (Letterboxd without `include`, IMDb's promotions).
- Decoding HTML entities (Stack Overflow).

## Configuration

Searches are configured the way Searchio! does it: one JSON file per search, in `$alfred_workflow_data/searches/`, with a keyword in Alfred that reveals the folder. The presets ship in the workflow folder and are copied there, and a user adds a search by adding a file. A site can have several searches (Wikipedia in two languages, Apple Music and the Mac App Store).

A Searchio! search file, for reference:

```json
{
  "title": "Wikipedia (English)",
  "keyword": "w",
  "icon": "icons/engines/wikipedia.png",
  "suggest_url": "https://en.wikipedia.org/w/api.php?action=opensearch&search={query}",
  "search_url": "https://en.wikipedia.org/wiki/{query}",
  "jsonpath": "$[1][*]",
  "pcencode": true
}
```

The search's ID is the file's name. `jsonpath` picks the completions out of the response (`$[1][*]` is the second element of an OpenSearch array), `search_url` is what Enter opens with the chosen completion as `{query}`, and `pcencode` percent-encodes the query instead of using `+` for spaces. A results search needs the same fields plus the mappings in "What a site definition has to express".

Each search having its own keyword is the hard part, because Alfred only takes keywords from Script Filter objects in `info.plist`. Searchio! handles it by rewriting its own `info.plist`: its `reload` command removes the Script Filters it generated earlier and adds one per search file, each running `./search <id> "$1"` and connected to one shared Open URL action. It has to run again after a search file changes, and after a workflow update, which replaces `info.plist` (Searchio! records the version it last restored for in its data folder and reloads when that differs).

## Caveats

- Most of these endpoints are unofficial (Google, Amazon, eBay, IMDb, Goodreads, Steam, Letterboxd) and can change or close without notice. The documented ones are Wikipedia, GitHub, Stack Exchange, Hacker News (Algolia), Apple's iTunes Search, npm, Open Library and MusicBrainz.
- Each endpoint has only been tried with one or two requests, not at typing speed.

## Still to do

- Choose which sites ship as presets, and whether each returns completions or results.
- Choose how each search gets its keyword: generating Script Filters in `info.plist` as Searchio! does, or one keyword followed by the search's name, which needs no generated objects. Generating them means a linked copy of the workflow changes the `info.plist` tracked in this repo whenever searches change, so the generated objects have to be kept out of commits.
- Choose the definition format: a template syntax that covers the list above, with an adapter function for the sites it can't, and whether Searchio!'s files are read as they are.
- Work out thumbnail loading. IMDb Suggest downloads each poster in turn before returning results, which is slow enough that it has a setting to turn posters off.
- Try each endpoint at typing speed to find out where rate limits bite.
