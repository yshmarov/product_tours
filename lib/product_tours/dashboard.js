/*
 * product_tours dashboard — the list and a tutorial's page, drawn in the browser
 * from the dashboard's JSON API (<mount>/dashboard/...), and the helpers the
 * server-rendered forms need. Served as a same-origin script so it works under
 * strict CSPs (no inline handlers), with no framework and no build step.
 *
 * The list and a tutorial's page are a shell: a <script data-product-tours-dashboard>
 * config block (which page this is, the API's path, the CSRF token, the labels)
 * and an empty #pt-inbox. Two pages fill it:
 *
 *   index   the list, with the selected tutorial beside it (?tour_id=)
 *   show    one tutorial on its own (/tours/:id)
 *
 * The new and edit forms have neither, and use only the form helpers.
 *
 * Two sections follow: what only this gem has, then the shared core every gem
 * in the family draws its dashboard with. What people write is only ever set
 * as text (textContent, attribute values), never as HTML, except a tutorial's
 * description: see descriptionPreview.
 */
(function () {
  "use strict";

  var GEM = "product_tours";
  var ROOT_ID = "pt-inbox";
  var config = null;
  var strings = {};

  /* -------------------------------------------------------------------------
   * GEM-SPECIFIC — product_tours only: what a row and a tutorial look like,
   * what can be done to one, and the helpers of the new and edit forms.
   * ----------------------------------------------------------------------- */

  var DASH = "—";

  function pages() {
    return {
      path: "/tours",
      param: "tour_id",
      list: "tours",
      record: "tour",
      defaultStatus: config.default_status,
      search: true,
      selects: [],
      row: tourRow,
      detail: tourPanel,
      onList: keySuggestions
    };
  }

  function tourRow(tour) {
    var meta = [el("code", { class: "key", text: tour.key })];
    if (tour.provider) meta.push(el("span", { text: tour.provider_label }));
    return {
      main: [
        el("span", { class: "record-topline" }, [statusBadge(tour.status)]),
        el("span", { class: "record-copy", text: tour.title }),
        el("span", { class: "muted record-meta" }, meta)
      ],
      side: el("span", { class: "record-side", "aria-hidden": "true", text: tour.provider ? "▶" : "→" })
    };
  }

  // The search field suggests the keys of the tutorials in the tab, and a Clear
  // link appears while a search is on. Called with every list the server sends.
  function keySuggestions(data, root) {
    var filters = root.querySelector("form.filters");
    var search = filters && filters.querySelector("input[name=q]");
    if (!search) return;

    var suggestions = document.getElementById("product-tour-key-options");
    if (!suggestions) {
      suggestions = el("datalist", { id: "product-tour-key-options" });
      search.setAttribute("list", suggestions.id);
      filters.insertBefore(suggestions, search.nextSibling);
    }
    var keys = data.keys.join("\n");
    if (suggestions.getAttribute("data-keys") !== keys) {
      suggestions.setAttribute("data-keys", keys);
      suggestions.textContent = "";
      data.keys.forEach(function (key) { suggestions.appendChild(el("option", { value: key })); });
    }

    var clear = filters.querySelector("a.filters-clear");
    if (data.query && !clear) {
      // A state link, so the shared core's click handler clears it in place.
      clear = el("a", { class: "button filters-clear", href: config.index_path, text: strings.clear, "data-turbo": "false" });
      clear.setAttribute("data-state", JSON.stringify({ status: config.default_status, q: "", page: 1, record: null }));
      filters.appendChild(clear);
    } else if (!data.query && clear) {
      clear.remove();
    }
  }

  // ui is the page around the panel: see openRecord in the shared core.
  function tourPanel(tour, ui) {
    var path = "/tours/" + encodeURIComponent(tour.id);
    return el("section", { class: "detail-panel" }, [
      el("div", { class: "detail-scroll" }, [
        ui.errors, previewCard(tour, ui), detailsCard(tour, path, ui), translationsCard(tour, path, ui)
      ])
    ]);
  }

  // The tutorial as a reader meets it. Its title is the page's h1 on its own
  // page and an h2 beside the list.
  function previewCard(tour, ui) {
    var card = el("article", { class: "card pad preview-card" }, [el(ui.index ? "h2" : "h1", { text: tour.title })]);
    if (tour.video) card.appendChild(videoPreview(tour));
    if (tour.description_html) card.appendChild(descriptionPreview(tour.description_html));
    var action = el("div", { class: "preview-action" });
    if (tour.has_back) action.appendChild(el("span", { class: "preview-back", text: strings.preview_back }));
    action.appendChild(el("span", { class: "button primary", text: tour.action_label }));
    card.appendChild(action);
    return card;
  }

  function videoPreview(tour) {
    var video = tour.video;
    var player;
    if (video.kind === "iframe") {
      player = el("iframe", {
        src: video.url, title: tour.title, allow: "autoplay; fullscreen; picture-in-picture", allowfullscreen: ""
      });
    } else {
      player = el("video", {
        src: video.url, controls: "", playsinline: "", preload: "metadata", poster: video.thumbnail_url,
        "data-video-first-frame": ""
      });
      showFirstVideoFrame(player);
    }
    return el("div", { class: "video-preview" }, [player]);
  }

  // The ONE place the dashboard sets HTML, and an exception to "text only": a
  // description is rich text, so it is HTML by design. `html` is Action Text's
  // own rendering of it, sanitised on the server (QueueController#tour_json);
  // nothing else is ever set as HTML. As a second line of defence it is parsed
  // in an inert <template> first, and anything that could run is removed
  // before it joins the page.
  function descriptionPreview(html) {
    var box = el("div", { class: "description-preview" });
    var template = document.createElement("template");
    template.innerHTML = html;
    template.content.querySelectorAll("script, style, iframe, object, embed, link, meta, base").forEach(function (node) {
      node.remove();
    });
    template.content.querySelectorAll("*").forEach(function (node) {
      Array.prototype.slice.call(node.attributes).forEach(function (attribute) {
        if (/^on/i.test(attribute.name) || /^\s*(javascript|vbscript):/i.test(attribute.value)) {
          node.removeAttribute(attribute.name);
        }
      });
    });
    box.appendChild(template.content);
    return box;
  }

  function detailsCard(tour, path, ui) {
    var rows = [
      [strings.key, el("code", { class: "key", text: tour.key })],
      [strings.language, el("span", { class: "badge locale", text: tour.locale })],
      [strings.publication_status, statusBadge(tour.status)],
      [strings.video_url, tour.video_url || DASH]
    ];
    if (config.poster_supported) rows.push([strings.poster_url, tour.poster_url || DASH]);
    if (config.captions_supported) rows.push([strings.captions_url, tour.captions_url || DASH]);
    rows.push(
      [strings.action_label, tour.action_label],
      [strings.action_url, tour.action_url || DASH],
      [strings.next_tour, nextTour(tour)]
    );

    var card = el("article", { class: "card pad details-card" }, [definitions(rows)]);
    if (tour.video_url) {
      var refresh = el("button", { type: "button", class: "button small refresh-button", text: strings.refresh_metadata });
      refresh.addEventListener("click", function () {
        ui.write("POST", path + "/refresh_video_metadata", null, ui.update);
      });
      card.appendChild(refresh);
    }
    if (tour.video_metadata) card.appendChild(el("pre", { class: "metadata", text: tour.video_metadata }));
    card.appendChild(actions(tour, path, ui));
    return card;
  }

  function nextTour(tour) {
    if (!tour.next_tour) return DASH;
    var fragment = document.createDocumentFragment();
    fragment.append(
      el("a", { href: tour.next_tour.path, text: tour.next_tour.title }), " ",
      el("code", { class: "key", text: tour.action_tour_key })
    );
    return fragment;
  }

  // A draft leads with Publish, a published tutorial with Edit.
  function actions(tour, path, ui) {
    var draft = tour.status === "draft";
    var edit = el("a", { class: draft ? "button" : "button primary", href: tour.edit_path, text: strings.edit });
    var toggle = el("button", {
      type: "button", class: draft ? "button primary" : "button", text: draft ? strings.publish : strings.unpublish
    });
    toggle.addEventListener("click", function () {
      ui.write("PATCH", path + (draft ? "/publish" : "/unpublish"), null, ui.update);
    });
    var remove = el("button", { type: "button", class: "danger", text: strings.delete });
    remove.addEventListener("click", function () {
      if (window.confirm(strings.delete_confirm)) ui.write("DELETE", path, null, ui.close);
    });
    return el("div", { class: "actions details-actions" }, draft ? [toggle, edit, remove] : [edit, toggle, remove]);
  }

  function translationsCard(tour, path, ui) {
    var list = el("div", { class: "translation-list" });
    tour.translations.forEach(function (translation) {
      var name = el("span", { class: "translation-name" }, [el("span", { class: "badge locale", text: translation.name })]);
      if (translation.default) name.appendChild(el("span", { class: "muted", text: strings.default_language }));
      name.appendChild(statusBadge(translation.status));
      list.appendChild(el("div", { class: "translation-row" }, [
        name,
        translation.current ? el("span", { class: "muted", text: strings.current_language }) : translationLink(translation, ui)
      ]));
    });

    var card = el("article", { class: "card pad translations-card" }, [el("h2", { text: strings.languages }), list]);
    card.appendChild(tour.missing_locales.length
      ? translationForm(path, tour, ui)
      : el("p", { class: "muted translation-complete", text: strings.all_languages_added }));
    return card;
  }

  // Beside the list, another language opens in place; on a page of its own it
  // is that language's page.
  function translationLink(translation, ui) {
    if (ui.index) return ui.link({ record: translation.id }, strings.open);
    return el("a", { href: translation.path, text: strings.open });
  }

  // Adding a language ends on a server-rendered page: the new draft's form, or
  // the page of the translation that was there already.
  function translationForm(path, tour, ui) {
    var select = el("select", { name: "locale", id: "locale" }, tour.missing_locales.map(function (locale) {
      return el("option", { value: locale.value, text: locale.label });
    }));
    var form = el("form", { class: "translation-form" }, [
      el("div", { class: "field" }, [el("label", { for: "locale", text: strings.add_language }), select]),
      el("button", { type: "submit", class: "button", text: strings.add_translation })
    ]);
    form.addEventListener("submit", function (event) {
      event.preventDefault();
      ui.write("POST", path + "/add_translation", { locale: select.value }, function (data) {
        window.location.assign(data.url);
      });
    });
    return form;
  }

  function statusBadge(status) {
    return el("span", { class: "badge status-" + status, text: strings.statuses[status] || status });
  }

  // --- The new and edit forms ------------------------------------------------

  document.addEventListener("change", function (event) {
    if (event.target.matches("[data-action-target]")) syncActionPicker(event.target.closest("[data-action-picker]") || event.target.form);
    if (event.target.matches("[data-video-source]")) syncVideoSourcePicker(event.target.closest("[data-video-source-picker]"));
    if (event.target.matches("[name='tour[locale]']")) refreshTourOptions(event.target.form);
    if (event.target.matches("[data-action-tour-select]")) event.target.dataset.selectedKey = event.target.value;
    if (event.target.matches("[data-product-tour-key]")) normalizeKey(event.target, true);
    if (event.target.matches("[data-video-preview-input]")) scheduleVideoPreview(event.target, 0);
  });

  document.addEventListener("input", function (event) {
    if (event.target.matches("[data-product-tour-key]")) {
      normalizeKey(event.target, false);
      var valid = /^[a-z0-9]+(?:[._-][a-z0-9]+)*$/.test(event.target.value);
      event.target.setCustomValidity(valid || !event.target.value ? "" : "Use lowercase letters and numbers separated by ., _, or -.");
    }
    if (event.target.matches("[data-video-preview-input]")) scheduleVideoPreview(event.target, 400);
    if (event.target.matches("[data-rich-content]")) syncRichEditor(event.target.closest("[data-rich-editor]"));
  });

  document.addEventListener("focusout", function (event) {
    if (!event.target.matches("[data-product-tour-key]")) return;
    normalizeKey(event.target, true);
    event.target.setCustomValidity("");
  });

  document.addEventListener("click", function (event) {
    var button = event.target.closest && event.target.closest("[data-rich-command]");
    if (!button) return;
    var editor = button.closest("[data-rich-editor]");
    var content = editor && editor.querySelector("[data-rich-content]");
    if (!content) return;

    event.preventDefault();
    content.focus();
    var command = button.getAttribute("data-rich-command");
    var value = null;
    if (command === "createLink") {
      value = window.prompt("Link URL", "https://");
      if (!value) return;
    }
    document.execCommand(command, false, value);
    syncRichEditor(editor);
  });

  document.addEventListener("submit", function (event) {
    var editors = event.target.querySelectorAll && event.target.querySelectorAll("[data-rich-editor]");
    if (editors) editors.forEach(syncRichEditor);
  });

  function syncRichEditor(editor) {
    if (!editor) return;
    var input = editor.querySelector("[data-rich-input]");
    var content = editor.querySelector("[data-rich-content]");
    if (input && content) input.value = content.innerHTML;
  }

  function normalizeKey(input, final) {
    var value = input.value.toLowerCase()
      .replace(/[^a-z0-9._-]+/g, "_")
      .replace(/([._-])[._-]+/g, "$1")
      .replace(/^[._-]+/, "");
    if (final) value = value.replace(/[._-]+$/, "");
    input.value = value;
  }

  function showFirstVideoFrame(video) {
    function seek() {
      if (!Number.isFinite(video.duration) || video.duration <= 0 || video.currentTime > 0) return;
      try { video.currentTime = Math.min(0.1, video.duration / 2); } catch (_error) {}
    }
    video.addEventListener("loadedmetadata", seek, { once: true });
    if (video.readyState >= 1) seek();
  }

  function scheduleVideoPreview(input, delay) {
    if (input.disabled) return;
    window.clearTimeout(input._productToursPreviewTimer);
    input._productToursPreviewTimer = window.setTimeout(function () { loadVideoPreview(input); }, delay);
  }

  function loadVideoPreview(input) {
    var form = input.closest("form");
    var preview = form && form.querySelector("[data-video-preview]");
    if (!preview) return;

    var frame = preview.querySelector("[data-video-preview-frame]");
    var status = preview.querySelector("[data-video-preview-status]");
    var value = input.value.trim();
    var requestId = String(Date.now()) + Math.random();
    preview.dataset.requestId = requestId;
    frame.replaceChildren();
    status.textContent = "";
    preview.hidden = !value;
    if (!value) return;

    status.textContent = preview.dataset.loading;
    var endpoint = new URL(preview.dataset.endpoint, window.location.origin);
    endpoint.searchParams.set("url", value);
    fetch(endpoint.toString(), { credentials: "same-origin", headers: { Accept: "application/json" } })
      .then(function (response) {
        return response.json().catch(function () { return {}; }).then(function (payload) {
          if (!response.ok) throw new Error(payload.error || preview.dataset.error);
          return payload;
        });
      })
      .then(function (video) {
        if (preview.dataset.requestId !== requestId) return;
        renderVideoPreview(frame, video, form);
        status.textContent = "";
      })
      .catch(function (error) {
        if (preview.dataset.requestId !== requestId) return;
        status.textContent = error.message || preview.dataset.error;
      });
  }

  function renderVideoPreview(frame, video, form) {
    var player;
    if (video.kind === "iframe") {
      player = document.createElement("iframe");
      player.src = video.url;
      player.title = video.title || "Video preview";
      player.allow = "autoplay; fullscreen; picture-in-picture";
      player.setAttribute("allowfullscreen", "");
      player.referrerPolicy = "strict-origin-when-cross-origin";
    } else {
      player = document.createElement("video");
      player.src = video.url;
      player.controls = true;
      player.playsInline = true;
      player.preload = "metadata";
      if (video.thumbnail_url) player.poster = video.thumbnail_url;
      showFirstVideoFrame(player);
    }
    frame.appendChild(player);

    var title = form.querySelector("[name='tour[title]']");
    if (title && !title.value.trim() && video.title) title.value = video.title;
  }

  function syncActionPicker(scope) {
    if (!scope) return;
    var picker = scope.matches && scope.matches("[data-action-picker]") ? scope : scope.querySelector("[data-action-picker]");
    if (!picker) return;
    var selected = picker.querySelector("[data-action-target]:checked");
    var target = selected ? selected.value : "close";
    picker.querySelectorAll(".action-choice").forEach(function (choice) {
      choice.classList.toggle("selected", choice.contains(selected));
    });

    picker.parentElement.querySelectorAll("[data-action-fields]").forEach(function (fields) {
      var active = fields.getAttribute("data-action-fields") === target;
      fields.hidden = !active;
      fields.querySelectorAll("input, select, textarea").forEach(function (input) { input.disabled = !active; });
    });

    var label = picker.parentElement.querySelector("[data-action-label]");
    if (label) label.placeholder = target === "tour" ? "Next" : "Done";
  }

  function syncVideoSourcePicker(picker) {
    if (!picker) return;
    var selected = picker.querySelector("[data-video-source]:checked");
    var source = selected ? selected.value : "url";
    picker.querySelectorAll(".action-choice").forEach(function (choice) {
      choice.classList.toggle("selected", choice.contains(selected));
    });

    var section = picker.parentElement;
    section.querySelectorAll("[data-video-source-fields]").forEach(function (fields) {
      var active = fields.getAttribute("data-video-source-fields") === source;
      fields.hidden = !active;
      fields.querySelectorAll("input, select, textarea").forEach(function (input) {
        input.disabled = !active;
        if (input.type === "file") input.required = active && picker.dataset.hasUpload !== "true";
      });
    });

    var urlInput = section.querySelector("[data-video-preview-input]");
    if (source === "url" && urlInput && urlInput.value.trim()) scheduleVideoPreview(urlInput, 0);
  }

  function refreshTourOptions(form) {
    if (!form) return;
    var select = form.querySelector("[data-action-tour-select]");
    var data = form.querySelector("[data-action-tour-options]");
    var locale = form.querySelector("[name='tour[locale]']");
    if (!select || !data || !locale) return;

    var tours;
    try { tours = JSON.parse(data.textContent); } catch (_error) { return; }
    var selectedKey = select.dataset.selectedKey || select.value;
    var currentTourId = select.dataset.currentTourId;
    var placeholder = select.options.length ? select.options[0].textContent : "Select the next tour…";
    select.replaceChildren(new Option(placeholder, ""));

    tours.forEach(function (tour) {
      if (tour.locale !== locale.value || String(tour.id) === currentTourId) return;
      select.add(new Option(tour.label, tour.key));
    });
    select.value = selectedKey;
  }

  function initializeDashboard() {
    document.querySelectorAll("[data-video-source-picker]").forEach(syncVideoSourcePicker);
    document.querySelectorAll("[data-action-picker]").forEach(function (picker) {
      var form = picker.closest("form");
      refreshTourOptions(form);
      syncActionPicker(form);
    });
    document.querySelectorAll("[data-video-first-frame]").forEach(showFirstVideoFrame);
    document.querySelectorAll("[data-video-preview-input]").forEach(function (input) {
      if (!input.disabled && input.value.trim()) scheduleVideoPreview(input, 0);
    });
  }

  document.addEventListener("turbo:load", initializeDashboard);
  initializeDashboard();

  /* -------------------------------------------------------------------------
   * SHARED CORE — identical in testimonials, ideasbugs, product_tours and
   * i18n_proofreading. Diff it against a sibling gem before changing it, and
   * carry the change to the others. livechat's inbox is a conversation rather
   * than a queue of records, so it shares only the plumbing at the end.
   * ----------------------------------------------------------------------- */

  var POLL_MS = 15000;
  var SELECTED = {};
  SELECTED[GEM] = true;

  function ready(fn) {
    if (document.readyState === "loading") {
      document.addEventListener("DOMContentLoaded", fn);
    } else {
      fn();
    }
  }

  ready(function () {
    var block = document.querySelector("script[data-" + GEM.replace(/_/g, "-") + "-dashboard]");
    var root = document.getElementById(ROOT_ID);
    if (!block || !root) return;
    try { config = JSON.parse(block.textContent); } catch (e) { return; }
    strings = config.strings || {};
    // Turbo Drive restores a page from its cache as it was left, already drawn.
    root.textContent = "";

    var page = pages();
    if (config.mode === "index") queuePage(root, page);
    else if (config.mode === "show") recordPage(root, page);
  });

  // The list on the left, the selected record on the right. State lives in the
  // URL (status, q, the selects, page, the selected record), so every row, tab
  // and pager link is a real link, and Back walks through what was opened.
  function queuePage(root, page) {
    var state = stateFromUrl(page);
    var token = null;
    var listRequest = 0;
    var detail = el("main", { class: "dashboard-detail", "aria-label": strings.current });
    var tabs = el("div", { class: "tabs" });
    var filters = el("form", { class: "filters", role: "search" });
    var list = el("div", { class: "record-list" });
    var pager = el("div", { class: "pager" });
    var sidebar = el("aside", { class: "dashboard-sidebar", "aria-label": strings.list });
    var shell = el("div", { class: "dashboard-shell" }, [sidebar, detail]);
    if (page.defaultStatus) sidebar.appendChild(tabs);
    if (page.search || page.selects.length) sidebar.appendChild(filters);
    sidebar.append(list, pager);
    root.appendChild(shell);

    var selects = page.selects.map(function (options) {
      var select = el("select", { name: options.name, "aria-label": options.label });
      select.hidden = true;
      select.addEventListener("change", function () { filters.requestSubmit(); });
      filters.appendChild(select);
      return select;
    });
    var search = null;
    if (page.search) {
      search = el("input", {
        type: "search", name: "q", placeholder: strings.search_placeholder, "aria-label": strings.search
      });
      filters.append(search, el("button", { type: "submit", text: strings.search }));
    }

    filters.addEventListener("submit", function (event) {
      event.preventDefault();
      var next = { status: state.status, q: search ? search.value.trim() : "", page: 1, record: null };
      selects.forEach(function (select) { next[select.name] = select.value; });
      go(next);
    });

    // Plain left clicks on our own links navigate in place; anything else
    // (a new tab, a modifier) is left to the browser, since the href is real.
    root.addEventListener("click", function (event) {
      var link = event.target.closest && event.target.closest("a[data-state]");
      if (!link || event.defaultPrevented || event.button !== 0) return;
      if (event.metaKey || event.ctrlKey || event.shiftKey || event.altKey) return;
      event.preventDefault();
      go(JSON.parse(link.getAttribute("data-state")));
    });
    window.addEventListener("popstate", onPopState);
    document.addEventListener("visibilitychange", check);
    var timer = setInterval(check, POLL_MS);

    var open = openRecord(detail, page, {
      index: true,
      link: stateLink,
      go: function (target) { go(within(target)); },
      changed: loadList,
      // Deleted, or a link to a record that is gone: show the list.
      close: function () {
        state.record = null;
        history.replaceState(SELECTED, "", urlFor(page, state));
        apply(true);
      },
      back: function () { return stateLink({ record: null }, strings.back); }
    });

    apply(true);

    function onPopState(event) {
      if (root.isConnected) {
        state = stateFromUrl(page);
        return apply(true);
      }
      // The host replaced the page (Turbo Drive). Back into one of our own
      // entries finds nothing of ours to update, so load it afresh.
      window.removeEventListener("popstate", onPopState);
      if (event.state && event.state[GEM] && !document.getElementById(ROOT_ID)) window.location.reload();
    }

    // Where a link inside a record leads: the same list, unless it names
    // another status, whose list starts from its first page.
    function within(target) {
      var next = {};
      Object.keys(state).forEach(function (key) { next[key] = state[key]; });
      if (target.status && target.status !== state.status) next.page = 1;
      Object.keys(target).forEach(function (key) { next[key] = target[key]; });
      return next;
    }

    function go(next) {
      var listChanged = Object.keys(next).some(function (key) {
        return key !== "record" && String(next[key] || "") !== String(state[key] || "");
      });
      state = next;
      history.pushState(SELECTED, "", urlFor(page, state));
      apply(listChanged);
    }

    function apply(reloadList) {
      if (search) search.value = state.q || "";
      shell.classList.toggle("has-selected", !!state.record);
      if (reloadList) loadList();
      else markActiveRow();
      if (state.record) open(state.record);
      else showNothingSelected();
    }

    function showNothingSelected() {
      open(null);
      detail.appendChild(el("div", { class: "empty-state" }, [
        el("h2", { text: strings.select }),
        el("p", { class: "muted", text: strings.select_hint })
      ]));
    }

    function loadList() {
      var request = ++listRequest;
      var params = { status: state.status, q: state.q, page: state.page > 1 ? state.page : null };
      selects.forEach(function (select) { params[select.name] = state[select.name]; });
      return api("GET", page.path + query(params)).then(function (response) {
        // A slower answer to an earlier click must not replace a newer one.
        if (!response.ok || request !== listRequest) return;
        var data = response.data;
        token = data.token;
        if (data.status) state.status = data.status;
        if (page.defaultStatus) renderTabs(data);
        renderSelects(data);
        renderRows(data);
        renderPager(data);
        if (page.onList) page.onList(data, root);
      }).catch(ignore);
    }

    // A cheap token first; the list itself only when something moved. Never
    // in a background tab, nor while a search is being typed.
    function check() {
      if (!root.isConnected) {
        clearInterval(timer);
        document.removeEventListener("visibilitychange", check);
        return;
      }
      if (document.hidden || (search && search.value.trim() !== (state.q || ""))) return;
      api("GET", page.path + "/token").then(function (response) {
        if (response.ok && response.data.token !== token) loadList();
      }).catch(ignore);
    }

    function renderTabs(data) {
      redraw(tabs, function () {
        Object.keys(data.counts).forEach(function (status) {
          var link = stateLink({ status: status, page: 1, record: null });
          if (status === data.status) {
            link.className = "active";
            link.setAttribute("aria-current", "true");
          }
          link.append(strings.statuses[status] || status, " ");
          link.appendChild(el("span", { class: "count", text: String(data.counts[status]) }));
          tabs.appendChild(link);
        });
      });
    }

    // A select with nothing to choose between stays hidden.
    function renderSelects(data) {
      selects.forEach(function (select, index) {
        if (select === document.activeElement && !select.hidden && select.value === (state[select.name] || "")) return;
        var options = page.selects[index].options(data);
        select.hidden = options.length < 2;
        select.textContent = "";
        select.appendChild(el("option", { value: "", text: page.selects[index].all }));
        options.forEach(function (option) {
          select.appendChild(el("option", { value: option.value, text: option.label }));
        });
        select.value = state[select.name] || "";
        if (select.selectedIndex < 0) select.value = "";
      });
    }

    function renderRows(data) {
      var records = data[page.list];
      redraw(list, function () {
        if (!records.length) return list.appendChild(el("div", { class: "empty", text: strings.empty }));
        records.forEach(function (record) {
          var parts = page.row(record);
          var row = stateLink({ record: record.id });
          row.className = "record-row";
          row.setAttribute("data-record-id", record.id);
          row.appendChild(el("span", { class: "record-main" }, parts.main));
          if (parts.side) row.appendChild(parts.side);
          list.appendChild(row);
        });
      });
      markActiveRow();
    }

    function renderPager(data) {
      redraw(pager, function () {
        pager.append(
          el("span", {}, data.page > 1 ? [stateLink({ page: data.page - 1, record: null }, strings.newer)] : []),
          el("span", {}, data.more ? [stateLink({ page: data.page + 1, record: null }, strings.older)] : [])
        );
      });
    }

    function markActiveRow() {
      list.querySelectorAll(".record-row").forEach(function (row) {
        var active = String(state.record) === row.getAttribute("data-record-id");
        row.classList.toggle("active", active);
        if (active) row.setAttribute("aria-current", "true");
        else row.removeAttribute("aria-current");
      });
    }

    // The list refreshes under whoever is tabbing through it: put the focus
    // back on the link that leads where the focused one did.
    function redraw(container, draw) {
      var focused = container.contains(document.activeElement) ? document.activeElement.getAttribute("href") : null;
      container.textContent = "";
      draw();
      if (!focused) return;
      container.querySelectorAll("a[data-state]").forEach(function (link) {
        if (link.getAttribute("href") === focused) link.focus({ preventScroll: true });
      });
    }

    function stateLink(target, text) {
      var next = within(target);
      // data-turbo="false": in a host layout running Turbo Drive, these
      // clicks are ours to handle in place, not Turbo visits.
      var link = el("a", { href: urlFor(page, next), text: text, "data-turbo": "false" });
      link.setAttribute("data-state", JSON.stringify(next));
      return link;
    }
  }

  // One record, filling the page: what a link from an email or the host opens.
  function recordPage(root, page) {
    var blank = { status: page.defaultStatus, page: 1 };
    var href = function (target) {
      return urlFor(page, { status: target.status || blank.status, page: 1, record: target.record });
    };
    openRecord(root, page, {
      link: function (target, text) { return el("a", { href: href(target), text: text }); },
      go: function (target) { window.location.assign(href(target)); },
      changed: function () {},
      close: function () { window.location.assign(config.index_path); }
    })(config.record_id);
  }

  // Draws one record into `container`, and returns the function that does it
  // for an id (or clears it, for null). page.detail builds the panel from the
  // record and a `ui` to act through:
  //
  //   ui.errors         the element a refused write explains itself in
  //   ui.write          sends a change; its callback gets the response data
  //   ui.update         redraws the panel from a response, and the list; the
  //                     panel stays scrolled and focused where it was
  //   ui.open/ui.link   go to, or link to, another { status, record }
  //   ui.close          leaves a record that is gone
  function openRecord(container, page, around) {
    var shown = null;
    var request = 0;
    var pressed = -1;

    return function open(id) {
      if (id !== null && String(id) === String(shown)) return;
      shown = id;
      pressed = -1;
      request += 1;
      container.textContent = "";
      if (id === null) return;

      var current = request;
      api("GET", page.path + "/" + encodeURIComponent(id)).then(function (response) {
        if (current !== request) return;
        if (response.status === 404) return around.close();
        if (response.ok) draw(response.data);
      }).catch(ignore);

      function draw(data) {
        var before = container.querySelector(".detail-scroll");
        var top = before ? before.scrollTop : 0;
        var errors = el("p", { class: "flash alert", role: "alert" });
        errors.hidden = true;
        var ui = {
          errors: errors,
          index: !!around.index,
          link: around.link,
          // Forget what is shown, so going to this same record draws it afresh.
          open: function (target) { shown = null; around.changed(); around.go(target); },
          close: function () { shown = null; around.close(); },
          update: function (next) { around.changed(); draw(next); },
          write: function (method, path, fields, done) { write(method, path, fields, done, errors, current); }
        };
        container.textContent = "";
        if (around.back) container.appendChild(el("p", { class: "mobile-back" }, [around.back()]));
        container.appendChild(page.detail(data[page.record], ui));
        var after = container.querySelector(".detail-scroll");
        if (after) after.scrollTop = top;
        // The button just pressed is gone with the old panel: focus the one in
        // its place, so a keyboard carries on from there.
        var buttons = container.querySelectorAll("button");
        if (pressed >= 0 && buttons.length) buttons[Math.min(pressed, buttons.length - 1)].focus({ preventScroll: true });
        pressed = -1;
      }

      // Disables the panel's buttons while a change is on its way, so a double
      // click is one change.
      function write(method, path, fields, done, errors, from) {
        var buttons = Array.prototype.slice.call(container.querySelectorAll("button:not([disabled])"));
        // Noted before disabling, which takes the focus away.
        pressed = Array.prototype.indexOf.call(container.querySelectorAll("button"), document.activeElement);
        var release = function () { buttons.forEach(function (button) { button.disabled = false; }); };
        var body = null;
        if (fields) {
          body = new FormData();
          Object.keys(fields).forEach(function (key) { body.append(key, fields[key]); });
        }
        buttons.forEach(function (button) { button.disabled = true; });
        errors.hidden = true;
        api(method, path, body).then(function (response) {
          release();
          if (from !== request) return around.changed();
          if (response.ok) return done(response.data);
          if (response.status === 404) {
            shown = null;
            return around.close();
          }
          errors.hidden = false;
          errors.textContent = ((response.data && response.data.errors) || []).join(" ");
        }).catch(release);
      }
    };
  }

  // The status a record is in is lit and inert; every other one moves it there.
  function statusSwitch(statuses, current, onPick) {
    var node = el("div", { class: "status-switch" });
    Object.keys(statuses).forEach(function (status) {
      var button = el("button", { type: "button", class: "status-" + status, text: statuses[status] });
      if (status === current) {
        button.classList.add("current");
        button.setAttribute("aria-current", "true");
      } else {
        button.title = strings["move_to_" + status] || statuses[status];
        button.addEventListener("click", function () { onPick(status); });
      }
      node.appendChild(button);
    });
    return node;
  }

  // <dl> from [label, value, class] rows, leaving out those with no value.
  function definitions(rows) {
    var node = el("dl");
    rows.forEach(function (row) {
      if (row[1] === null || row[1] === undefined || row[1] === "") return;
      node.append(el("dt", { text: row[0] }), el("dd", { class: row[2] }, [row[1]]));
    });
    return node;
  }

  // A URL someone submitted. Only http(s) becomes a link.
  function outsideLink(url) {
    if (!/^https?:\/\//i.test(url)) return String(url);
    return el("a", { href: url, target: "_blank", rel: "noopener", text: url });
  }

  function timeEl(iso) {
    return el("span", { class: "muted record-time", title: dateTime(iso), text: timeAgo(iso) });
  }

  function fill(template, values) {
    return String(template).replace(/%\{(\w+)\}/g, function (_match, key) { return values[key]; });
  }

  function dateTime(iso) {
    if (!iso) return "";
    var options = { dateStyle: "medium", timeStyle: "short" };
    try {
      return new Date(iso).toLocaleString(config.locale, options);
    } catch (e) {
      return new Date(iso).toLocaleString("en", options);
    }
  }

  function stateFromUrl(page) {
    var params = new URLSearchParams(window.location.search);
    var state = {
      status: params.get("status") || page.defaultStatus || "",
      q: params.get("q") || "",
      page: Math.max(parseInt(params.get("page"), 10) || 1, 1),
      record: params.get(page.param) || null
    };
    page.selects.forEach(function (select) { state[select.name] = params.get(select.name) || ""; });
    return state;
  }

  function urlFor(page, state) {
    var params = {
      status: state.status === page.defaultStatus ? null : state.status,
      q: state.q,
      page: state.page > 1 ? state.page : null
    };
    page.selects.forEach(function (select) { params[select.name] = state[select.name]; });
    params[page.param] = state.record;
    return config.index_path + query(params);
  }

  // --- Links in text ---------------------------------------------------------

  // Text, with web addresses and emails as links. Built from text nodes and
  // anchors only, never HTML, and only http(s) and mailto hrefs come out.
  var LINK_PATTERN = /\b(?:https?:\/\/|www\.)[^\s<>"]+|[A-Za-z0-9._%+-]+@[A-Za-z0-9.-]+\.[A-Za-z]{2,}/gi;

  function linkify(parent, text) {
    var index = 0;
    var match;
    LINK_PATTERN.lastIndex = 0;
    while ((match = LINK_PATTERN.exec(text))) {
      var found = trimLink(match[0]);
      var href = linkHref(found);
      if (!href) continue;
      if (match.index > index) parent.appendChild(document.createTextNode(text.slice(index, match.index)));
      var link = el("a", { class: "msg-link", href: href, text: found });
      if (href.indexOf("mailto:") !== 0) {
        link.target = "_blank";
        link.rel = "noopener noreferrer";
      }
      parent.appendChild(link);
      index = match.index + found.length;
      LINK_PATTERN.lastIndex = index;
    }
    if (index < text.length) parent.appendChild(document.createTextNode(text.slice(index)));
  }

  // Sentence punctuation after a link isn't part of it, nor is a closing
  // bracket the link never opened: "(see https://x.com/a)" links x.com/a.
  function trimLink(url) {
    while (url.length) {
      var last = url.charAt(url.length - 1);
      var pair = { ")": "(", "]": "[", "}": "{" }[last];
      if (".,;:!?'\"*_".indexOf(last) !== -1 ||
          (pair && url.split(pair).length < url.split(last).length)) {
        url = url.slice(0, -1);
      } else {
        break;
      }
    }
    return url;
  }

  function linkHref(text) {
    if (/^https?:\/\/[^/?#.]+\.[^/?#]/i.test(text)) return text;
    if (/^www\.[^/?#.]+\.[^/?#]/i.test(text)) return "https://" + text;
    if (text.indexOf("@") > 0 && !/^[a-z]+:/i.test(text)) return "mailto:" + text;
    return null;
  }

  // --- Plumbing --------------------------------------------------------------

  // Every request to the dashboard's API. Writes carry the CSRF token from the
  // config block. A response that is not JSON is not the API answering — a
  // host's login redirect after the session expired, or an error page — so
  // reload and let the server say what it says to a full page load.
  function api(method, path, body) {
    var headers = { Accept: "application/json" };
    if (method !== "GET") headers["X-CSRF-Token"] = config.csrf_token;
    return fetch(config.api + path, {
      method: method, headers: headers, body: body || undefined, credentials: "same-origin"
    }).then(function (response) {
      if (response.status === 204) return { ok: true, status: 204, data: null };
      var type = response.headers.get("content-type") || "";
      if (response.redirected || type.indexOf("application/json") === -1) return reloadOnce();
      return response.json().then(function (data) {
        // Signed out (401/403), or a 422 that is not a validation error: the
        // CSRF token went stale, and a fresh page carries a fresh one.
        var stale = response.status === 422 && !(data && data.errors);
        if (response.status === 401 || response.status === 403 || stale) return reloadOnce();
        return { ok: response.ok, status: response.status, data: data };
      });
    });
  }

  // Reload, but never in a loop: the page itself may render fine while the
  // API keeps failing (an error page from a proxy, a host rescue_from). After
  // one reload in a minute, the failure is left to the next poll.
  function reloadOnce() {
    var key = GEM + ":dashboard-reloaded-at";
    var last = 0;
    try { last = parseInt(window.sessionStorage.getItem(key), 10) || 0; } catch (e) { /* storage off */ }
    if (Date.now() - last > 60000) {
      try { window.sessionStorage.setItem(key, String(Date.now())); } catch (e) { /* storage off */ }
      window.location.reload();
    }
    return Promise.reject(new Error("Not a dashboard API response"));
  }

  function query(params) {
    var parts = [];
    Object.keys(params).forEach(function (key) {
      var value = params[key];
      if (value === null || value === undefined || value === "") return;
      parts.push(encodeURIComponent(key) + "=" + encodeURIComponent(value));
    });
    return parts.length ? "?" + parts.join("&") : "";
  }

  // Builds an element. Every value lands as an attribute or as text, so
  // nothing a person submitted can ever become markup.
  function el(tag, attrs, children) {
    var node = document.createElement(tag);
    Object.keys(attrs || {}).forEach(function (key) {
      var value = attrs[key];
      if (value === null || value === undefined) return;
      if (key === "text") node.textContent = value;
      else if (key === "class") node.className = value;
      else node.setAttribute(key, value);
    });
    (children || []).forEach(function (child) {
      node.appendChild(typeof child === "object" ? child : document.createTextNode(String(child)));
    });
    return node;
  }

  function timeAgo(iso) {
    if (!iso || !window.Intl || !Intl.RelativeTimeFormat) return "";
    var seconds = (new Date(iso).getTime() - Date.now()) / 1000;
    var units = [["year", 31536000], ["month", 2592000], ["week", 604800], ["day", 86400],
                 ["hour", 3600], ["minute", 60], ["second", 1]];
    var format;
    try {
      format = new Intl.RelativeTimeFormat(config.locale, { numeric: "auto" });
    } catch (e) {
      format = new Intl.RelativeTimeFormat("en", { numeric: "auto" });
    }
    for (var i = 0; i < units.length; i++) {
      if (Math.abs(seconds) >= units[i][1] || units[i][0] === "second") {
        return format.format(Math.round(seconds / units[i][1]), units[i][0]);
      }
    }
    return "";
  }

  function ignore() { /* a transient network error: the next tick retries */ }
})();
