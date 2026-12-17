# frozen_string_literal: true

module ProductTours
  module DashboardHelper
    # The labels dashboard.js renders with, so the dashboard speaks the
    # request's locale without a second copy of them. Name in the config =>
    # translation key under `product_tours`, and its default.
    STRINGS = {
      list: ['dashboard.tours', 'Tutorials'],
      current: ['dashboard.current_tour', 'Current tutorial'],
      search: ['dashboard.search', 'Search'],
      search_placeholder: ['dashboard.search_key', 'Search key'],
      clear: ['dashboard.clear_filters', 'Clear'],
      empty: ['dashboard.empty', 'Nothing here yet.'],
      newer: ['dashboard.newer', '← Newer'],
      older: ['dashboard.older', 'Older →'],
      back: ['dashboard.back', 'All tutorials'],
      select: ['dashboard.select_tour', 'Select a tutorial'],
      select_hint: ['dashboard.select_tour_hint', 'Open a tutorial to preview or edit it.'],
      preview_back: %w[back Back],
      key: ['dashboard.key', 'Key'],
      language: ['dashboard.language', 'Language'],
      publication_status: ['dashboard.publication_status', 'Publication status'],
      video_url: ['dashboard.video_url', 'Video URL'],
      poster_url: ['dashboard.poster_url', 'Poster image URL'],
      captions_url: ['dashboard.captions_url', 'Captions file URL (WebVTT)'],
      action_label: ['dashboard.action_label', 'Action label'],
      action_url: ['dashboard.action_url', 'Action URL'],
      next_tour: ['dashboard.next_tour', 'Next tutorial'],
      refresh_metadata: ['dashboard.refresh_metadata', 'Refresh video data'],
      publish: ['dashboard.publish', 'Publish'],
      unpublish: ['dashboard.unpublish', 'Move to drafts'],
      edit: ['dashboard.edit', 'Edit'],
      delete: ['dashboard.delete', 'Delete'],
      delete_confirm: ['dashboard.delete_confirm', 'Delete this tutorial?'],
      languages: ['dashboard.languages', 'Languages'],
      default_language: ['dashboard.default_language', 'Default'],
      current_language: ['dashboard.current_language', 'Current'],
      open: ['dashboard.open', 'Open'],
      add_language: ['dashboard.add_language', 'Add another language'],
      add_translation: ['dashboard.add_translation', 'Add translation'],
      all_languages_added: ['dashboard.all_languages_added', 'All available languages have been added.']
    }.each_value(&:freeze).freeze

    # Everything dashboard.js needs to render one page: which page it is, where
    # the JSON lives, the CSRF token for writes (here rather than in a meta tag,
    # which a host layout may not carry) and the labels.
    def product_tours_dashboard_config(mode, **extra)
      mount = root_path.chomp('/')
      strings = STRINGS.transform_values { |(key, default)| t("product_tours.#{key}", default: default) }
      strings[:statuses] = ProductTours::Tour::DASHBOARD_STATUSES.index_with(&:humanize)

      {
        mode: mode,
        api: "#{mount}/dashboard",
        index_path: tours_path,
        default_status: ProductTours::Tour::DASHBOARD_STATUSES.first,
        csrf_token: form_authenticity_token,
        locale: I18n.locale,
        poster_supported: ProductTours::Tour.poster_supported?,
        captions_supported: ProductTours::Tour.captions_supported?,
        strings: strings,
        **extra
      }
    end

    # The config as an inline JSON block, safe inside <script>: json_escape
    # turns <, > and & into \u escapes, so no value can close the tag early.
    def product_tours_dashboard_config_tag(config)
      tag.script(raw(json_escape(config.to_json)), type: 'application/json', data: { product_tours_dashboard: '' })
    end
  end
end
