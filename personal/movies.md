---
layout: page
title: Movies
permalink: /personal/movies/
nav: false
---

A diary of what I've watched, pulled automatically from [Letterboxd](https://letterboxd.com/jhowe/).

{% assign stats = site.data.movie_stats %}
{% if stats.film_count %}
<div class="movie-stats">
  <div class="stat">
    <div class="stat-number">{{ stats.film_count }}</div>
    <div class="stat-label">Films</div>
  </div>
  <div class="stat">
    <div class="stat-number">{{ stats.hours_watched }}</div>
    <div class="stat-label">Hours</div>
  </div>
  <div class="stat">
    <div class="stat-number">{{ stats.director_count }}</div>
    <div class="stat-label">Directors</div>
  </div>
  <div class="stat">
    <div class="stat-number">{{ stats.country_count }}</div>
    <div class="stat-label">Countries</div>
  </div>
</div>
{% endif %}

{% assign favorites = site.data.favorites %}
{% if favorites.size > 0 %}
<div class="section-label">Four Favourites</div>
<div class="favorite-films">
  {% for film in favorites %}
  {% assign fav_key = film.title | append: "|" | append: film.year %}
  {% assign fav_meta = site.data.movie_metadata[fav_key] %}
  <div class="favorite-film">
    {% if fav_meta.poster %}
      <img src="{{ fav_meta.poster }}" alt="{{ film.title }} ({{ film.year }}) poster">
    {% else %}
      <div class="favorite-film-placeholder">{{ film.title }}</div>
    {% endif %}
    <div class="favorite-film-title">{{ film.title }}</div>
  </div>
  {% endfor %}
</div>
{% assign fq = site.data.favorites_quotes %}
{% if fq.quotes.size > 0 %}
<figure class="favorites-praise">
  <svg width="0" height="0" style="position:absolute" aria-hidden="true">
    <symbol id="laurel" viewBox="0 0 20 40">
      <path d="M15 39 C6 31 3 18 9 2" fill="none" stroke="currentColor" stroke-width="1.3" stroke-linecap="round"/>
      <g fill="currentColor">
        <ellipse cx="9.2" cy="33" rx="1.9" ry="4.2" transform="rotate(-55 9.2 33)"/>
        <ellipse cx="5.6" cy="25.5" rx="1.9" ry="4.2" transform="rotate(-35 5.6 25.5)"/>
        <ellipse cx="4" cy="17.5" rx="1.9" ry="4.2" transform="rotate(-15 4 17.5)"/>
        <ellipse cx="4.6" cy="9.5" rx="1.8" ry="3.9" transform="rotate(8 4.6 9.5)"/>
        <ellipse cx="13.6" cy="30" rx="1.7" ry="3.8" transform="rotate(40 13.6 30)"/>
        <ellipse cx="10.4" cy="21.5" rx="1.7" ry="3.8" transform="rotate(25 10.4 21.5)"/>
        <ellipse cx="10" cy="12.5" rx="1.6" ry="3.6" transform="rotate(30 10 12.5)"/>
        <ellipse cx="9.6" cy="2.8" rx="1.5" ry="3" transform="rotate(15 9.6 2.8)"/>
      </g>
    </symbol>
  </svg>
  <div class="praise-quotes">
    {% for q in fq.quotes %}
    <blockquote class="praise">
      <p class="praise-text">“{{ q.text }}”</p>
      <footer class="praise-by">
        <svg class="laurel" width="15" height="30" aria-hidden="true"><use href="#laurel"/></svg>
        <span>{{ q.by }}</span>
        <svg class="laurel laurel-right" width="15" height="30" aria-hidden="true"><use href="#laurel"/></svg>
      </footer>
    </blockquote>
    {% endfor %}
  </div>
  <figcaption>On my Four Favourites, read out on <em>{{ fq.show }}</em>, “{{ fq.episode }}”{% if fq.url != "" %} · <a href="{{ fq.url }}">▶ Listen from {{ fq.time }}</a>{% else %} at {{ fq.time }}{% endif %}</figcaption>
</figure>
{% endif %}
{% endif %}

{% assign movies = site.data.movies | sort: "watched_date" | reverse %}
{% assign all_directors = site.data.movie_stats.all_directors %}

{% if site.data.movie_stats.top_genres.size > 0 or site.data.movie_stats.top_directors.size > 0 %}
<div class="movie-favorites">
  {% if site.data.movie_stats.top_genres.size > 0 %}
  <div>
    <div class="section-label">Favourite Genres</div>
    <div class="tags">
      {% for g in site.data.movie_stats.top_genres %}<span>{{ g.name }} ({{ g.count }})</span>{% endfor %}
    </div>
  </div>
  {% endif %}
  {% if site.data.movie_stats.top_directors.size > 0 %}
  <div>
    <div class="section-label">Favourite Directors</div>
    <div class="tags tags-blue">
      {% for d in site.data.movie_stats.top_directors %}<span>{{ d.name }} ({{ d.count }})</span>{% endfor %}
    </div>
    {% if site.data.movie_stats.top_women_directors.size > 0 %}
    <div class="tags tags-pink">
      {% for d in site.data.movie_stats.top_women_directors %}<span>{{ d.name }} ({{ d.count }})</span>{% endfor %}
    </div>
    {% endif %}
  </div>
  {% endif %}
</div>
{% endif %}

<div class="movie-controls">
  <label>
    Sort by
    <select id="movie-sort">
      <option value="date-desc">Watched (newest)</option>
      <option value="date-asc">Watched (oldest)</option>
      <option value="rating-desc">Rating (highest)</option>
      <option value="rating-asc">Rating (lowest)</option>
      {% if all_directors.size > 0 %}<option value="director">Director</option>{% endif %}
    </select>
  </label>
  {% if all_directors.size > 0 %}
  <label>
    Director
    <select id="movie-director-filter">
      <option value="">All directors</option>
      {% for d in all_directors %}<option value="{{ d }}">{{ d }}</option>{% endfor %}
    </select>
  </label>
  {% endif %}
</div>

<ul class="movie-list">
  {% for movie in movies %}
  {% assign meta_key = movie.title | append: "|" | append: movie.year %}
  {% assign meta = site.data.movie_metadata[meta_key] %}
  <li class="movie-row" data-date="{{ movie.watched_date }}" data-rating="{{ movie.rating }}" data-director="{% if meta.directors %}{{ meta.directors | join: '|' }}{% else %}{{ meta.director }}{% endif %}">
    <div class="movie-main">
      <a class="movie-title" href="{{ movie.url }}">{{ movie.title }}</a>
      <span class="movie-year">({{ movie.year }})</span>
      {% if movie.liked %}<span class="movie-liked" title="Liked">&hearts;</span>{% endif %}
      {% if movie.rewatch %}<span class="movie-rewatch" title="Rewatch">&#8635;</span>{% endif %}
      {% if meta.directors and meta.directors.size > 0 %}<span class="movie-director">{{ meta.directors | join: ", " }}</span>{% elsif meta.director %}<span class="movie-director">{{ meta.director }}</span>{% endif %}
    </div>
    <div class="movie-meta">
      {% if movie.rating %}
        <span class="movie-rating">
          {% assign full_stars = movie.rating | floor %}
          {% assign half_star = movie.rating | minus: full_stars %}
          {% for i in (1..full_stars) %}&#9733;{% endfor %}{% if half_star >= 0.5 %}&#189;{% endif %}
        </span>
      {% else %}
        <span class="movie-unknown">No Rating</span>
      {% endif %}
      {% if movie.watched_date != "" %}
        <span class="movie-date">{{ movie.watched_date | date: "%-d %b %Y" }}</span>
      {% else %}
        <span class="movie-unknown">No Date</span>
      {% endif %}
    </div>
  </li>
  {% endfor %}
</ul>

<script src="{{ site.baseurl }}/public/js/movies.js" defer></script>
