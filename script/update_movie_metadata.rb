#!/usr/bin/env ruby
# Enriches _data/movies.yml with genre/director data from TMDB, caching the
# result in _data/movie_metadata.yml keyed by "title|year" so already-looked-up
# films aren't re-queried on every run (TMDB is free but rate-limited, and most
# runs only add a handful of new films).
#
# Requires TMDB_API_KEY in the environment - either a v3 API key or a v4 Read
# Access Token both work, since requests are authenticated via the
# Authorization header (see themoviedb.org account settings -> API).
#
# Also writes a pre-computed _data/movie_stats.yml with top genres/directors,
# since counting a multi-valued field (a film can have several genres) per
# film across the whole list isn't something Liquid's filters handle well -
# far simpler to do that aggregation here in Ruby and let the page just
# display an already-sorted result.

require "net/http"
require "json"
require "yaml"
require "uri"

API_KEY = ENV.fetch("TMDB_API_KEY") { abort "TMDB_API_KEY is not set" }
MOVIES_PATH = File.join(__dir__, "..", "_data", "movies.yml")
FAVORITES_PATH = File.join(__dir__, "..", "_data", "favorites.yml")
METADATA_PATH = File.join(__dir__, "..", "_data", "movie_metadata.yml")
STATS_PATH = File.join(__dir__, "..", "_data", "movie_stats.yml")
POSTER_BASE = "https://image.tmdb.org/t/p/w500"

$tmdb_errors_logged = 0
# TMDB has two credential styles: a v3 API key (passed as ?api_key=) and a v4
# Read Access Token (passed as an Authorization: Bearer header). Since either
# could be what's stored in the secret, try Bearer first and fall back to the
# query-param style rather than guessing which one was configured.
$tmdb_auth_style = :bearer

def tmdb_get(path, params)
  uri = URI("https://api.themoviedb.org/3#{path}")
  request_with = lambda do |style|
    u = uri.dup
    req_params = params.dup
    headers = {}
    if style == :bearer
      headers["Authorization"] = "Bearer #{API_KEY}"
    else
      req_params[:api_key] = API_KEY
    end
    u.query = URI.encode_www_form(req_params)
    Net::HTTP.start(u.host, u.port, use_ssl: true) do |http|
      http.get(u.request_uri, headers)
    end
  end

  response = request_with.call($tmdb_auth_style)
  if response.code == "401" && $tmdb_auth_style == :bearer
    $tmdb_auth_style = :api_key
    response = request_with.call($tmdb_auth_style)
  end

  unless response.is_a?(Net::HTTPSuccess)
    if $tmdb_errors_logged < 3
      warn "TMDB request failed: #{path} -> #{response.code} #{response.body&.slice(0, 300)}"
      $tmdb_errors_logged += 1
    end
    return nil
  end

  JSON.parse(response.body)
end

# Title comparison ignoring case, accents and punctuation ("Se7en" stays
# distinct, but "Amélie"/"Amelie" and "Romeo + Juliet"/"Romeo+Juliet" match).
def norm_title(t)
  t.to_s.unicode_normalize(:nfkd).gsub(/\p{Mn}/, "").downcase.gsub("&", "and").gsub(/[^a-z0-9]/, "")
end

def exact_title?(r, title)
  [r["title"], r["original_title"]].any? { |t| norm_title(t) == norm_title(title) }
end

def release_year(r)
  r["release_date"].to_s[0, 4].to_i
end

# Prefer, in order: exact title, release year matching Letterboxd's, then the
# most-voted film (the well-known one over an obscure namesake).
def votes(r)
  r["vote_count"].to_i
end

# Best exact-title match. Letterboxd and TMDB can disagree on the year by one
# (Enemy is 2013 on Letterboxd, 2014 on TMDB), so a film a year either side
# wins over the same-year one when that one is obscure (< 50 votes) and the
# other has 10x the votes. A real same-year film keeps priority: Whiplash
# (2013, the short) stays distinct from Whiplash (2014).
def best_match(results, title, year)
  exact = results.select { |r| exact_title?(r, title) }.uniq { |r| r["id"] }
  same = exact.select { |r| release_year(r) == year.to_i }.max_by { |r| votes(r) }
  near = exact.select { |r| (release_year(r) - year.to_i).abs <= 1 }.max_by { |r| votes(r) }
  return near if same && near && near != same && votes(same) < 50 && votes(near) >= 10 * [votes(same), 1].max
  same || near
end

# Close-but-not-exact titles accepted only when clearly the same film:
# "Glass Onion" -> "Glass Onion: A Knives Out Mystery" (same year, TMDB title
# extends Letterboxd's), "School of Rock" -> "The School of Rock", or one or
# two characters different ("Ready or Not 2: Here I Come"). Anything looser
# (e.g. "Normal People" -> an unrelated film) is left unmatched.
def edit_distance(a, b)
  prev = (0..b.size).to_a
  a.each_char.with_index(1) do |ca, i|
    cur = [i]
    b.each_char.with_index(1) { |cb, j| cur << [prev[j] + 1, cur[j - 1] + 1, prev[j - 1] + (ca == cb ? 0 : 1)].min }
    prev = cur
  end
  prev.last
end

def close_match(results, title, year)
  q = norm_title(title)
  ok = results.select do |r|
    t = norm_title(r["title"])
    dy = (release_year(r) - year.to_i).abs
    (dy == 0 && q.size >= 4 && t.start_with?(q)) || (dy <= 1 && t == "the#{q}") ||
      (dy <= 1 && q.size >= 8 && edit_distance(t, q) <= 2)
  end
  ok.max_by { |r| votes(r) }
end

movies = YAML.load_file(MOVIES_PATH) || []
favorites = File.exist?(FAVORITES_PATH) ? (YAML.load_file(FAVORITES_PATH) || []) : []
metadata = File.exist?(METADATA_PATH) ? (YAML.load_file(METADATA_PATH) || {}) : {}

diary_films = movies.map { |m| [m["title"], m["year"]] }
favorite_films = favorites.map { |f| [f["title"], f["year"]] }
films = (diary_films + favorite_films).uniq
# A film "needs" a lookup if it's not cached at all, OR if it's cached from
# before "runtime"/"countries"/"director_gender" were added below -
# re-fetching those for already-cached films costs nothing extra since they
# come from the same /movie/{id} and /credits responses already being made
# for genres/poster/director.
# Entries cached before "tmdb_id" was stored were matched by the old rule
# (first search result from the right year, whatever its title), which picked
# e.g. "Class Enemy" for "Enemy" (2013). Re-look those up once with the rule
# in best_match below.
# MATCH_VERSION bumps whenever the matching rules change, so every film is
# re-checked once under the new rules (and only once).
MATCH_VERSION = 3
new_films = films.reject { |title, year| metadata["#{title}|#{year}"]&.fetch("match_version", nil) == MATCH_VERSION }

puts "#{films.size} unique films, #{new_films.size} not yet cached"

new_films.each do |title, year|
  key = "#{title}|#{year}"
  by_year = tmdb_get("/search/movie", { query: title, year: year })
  wider = tmdb_get("/search/movie", { query: title })
  next unless by_year && wider # TMDB error: keep the cached entry, retry next run
  results = (by_year["results"] || []) + (wider["results"] || [])
  match = best_match(results, title, year)

  # Letterboxd also lists some TV series (Chernobyl, Loki, The Last Dance).
  # The film search finds only lookalikes for those, so when there is no film
  # match, or only an obscure one (< 50 votes), check TV: a same-titled show
  # wins if it is the better-known title. Shows are recorded without
  # director/genre data, keeping them out of the stats.
  if match.nil? || votes(match) < 50
    tv = tmdb_get("/search/tv", { query: title, first_air_date_year: year })
    next unless tv
    show = (tv["results"] || []).select { |r| [r["name"], r["original_name"]].any? { |n| norm_title(n) == norm_title(title) } }.max_by { |r| votes(r) }
    if show && (match.nil? || votes(show) >= 10 * [votes(match), 1].max)
      metadata[key] = { "match_version" => MATCH_VERSION, "tv" => true, "tmdb_tv_id" => show["id"], "tmdb_title" => show["name"],
                        "genres" => [], "directors" => [], "director_genders" => [], "countries" => [] }
      print "t"
      sleep 0.25
      next
    end
  end
  match ||= close_match(results, title, year)

  unless match
    metadata[key] = { "match_version" => MATCH_VERSION, "unmatched" => true }
    print "?"
    sleep 0.25
    next
  end

  full = tmdb_get("/movie/#{match['id']}", {})
  credits = tmdb_get("/movie/#{match['id']}/credits", {})
  # Every credited director, not just the first: co-directed films (the Coens,
  # the Wachowskis, Dayton/Faris) count for each of them.
  director_crew = ((credits && credits["crew"]) || []).select { |c| c["job"] == "Director" }.uniq { |c| c["id"] }
  director = director_crew.first

  next unless full && credits # TMDB error: keep the cached entry, retry next run

  metadata[key] = {
    "match_version" => MATCH_VERSION,
    "tmdb_id" => match["id"],
    "tmdb_title" => match["title"],
    "genres" => full && full["genres"] ? full["genres"].map { |g| g["name"] } : [],
    "director" => director && director["name"],
    # TMDB's credits response already tags each crew member with a gender
    # code (0 unspecified, 1 female, 2 male, 3 non-binary) - free from the
    # same call, no extra request needed to build a "top women directors" list.
    "director_gender" => director && director["gender"],
    "directors" => director_crew.map { |c| c["name"] },
    "director_genders" => director_crew.map { |c| c["gender"] },
    "poster" => full && full["poster_path"] ? "#{POSTER_BASE}#{full['poster_path']}" : nil,
    "runtime" => full && full["runtime"],
    "countries" => full && full["production_countries"] ? full["production_countries"].map { |c| c["name"] } : [],
  }

  print "."
  sleep 0.25 # be polite to TMDB's rate limit
end
puts

File.write(METADATA_PATH, metadata.to_yaml)
puts "Wrote #{metadata.size} cached films to #{METADATA_PATH}"

# --- Aggregate stats, computed here rather than in Liquid ---

genre_counts = Hash.new(0)
director_counts = Hash.new(0)
director_genders = {}
country_counts = Hash.new(0)

films.each do |title, year|
  data = metadata["#{title}|#{year}"]
  next unless data

  (data["genres"] || []).each { |g| genre_counts[g] += 1 }
  names = data["directors"] || [data["director"]].compact
  genders = data["director_genders"] || [data["director_gender"]]
  names.each_with_index do |name, i|
    director_counts[name] += 1
    director_genders[name] = genders[i]
  end
  (data["countries"] || []).each { |c| country_counts[c] += 1 }
end

# TMDB gender code 1 = female.
women_director_counts = director_counts.select { |name, _| director_genders[name] == 1 }

# Hours watched counts every logged watch (a rewatch counts its runtime
# again), unlike the other stats which count each unique film once - so this
# sums over the diary rows in movies.yml, not the deduped `films` list.
total_minutes = diary_films.sum { |title, year| metadata["#{title}|#{year}"]&.fetch("runtime", nil) || 0 }

# Ties sort by name, so equal counts keep a stable order between runs.
top = ->(counts, n) { counts.sort_by { |name, c| [-c, name] }.first(n).map { |name, count| { "name" => name, "count" => count } } }
# Liquid has no built-in thousands-separator filter, so format for display here.
with_commas = ->(n) { n.to_s.reverse.gsub(/(\d{3})(?=\d)/, '\1,').reverse }

stats = {
  "film_count" => with_commas.call(films.size),
  "hours_watched" => with_commas.call((total_minutes / 60.0).round),
  "director_count" => with_commas.call(director_counts.keys.size),
  "country_count" => with_commas.call(country_counts.keys.size),
  "top_genres" => top.call(genre_counts, 8),
  "top_directors" => top.call(director_counts, 8),
  "top_women_directors" => top.call(women_director_counts, 4),
  # Full sorted director list for the page's filter dropdown - computed here
  # rather than in Liquid, which has no clean way to dedupe/sort a field
  # that lives in a separate joined data file.
  "all_directors" => director_counts.keys.sort,
}

File.write(STATS_PATH, stats.to_yaml)
puts "Wrote #{STATS_PATH}"
