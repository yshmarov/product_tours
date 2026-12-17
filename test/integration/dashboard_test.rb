# frozen_string_literal: true

require 'test_helper'

class DashboardTest < ActionDispatch::IntegrationTest
  # The block dashboard.js reads, parsed.
  def dashboard_config
    JSON.parse(css_select('script[data-product-tours-dashboard]').first.text)
  end

  test 'is forbidden without admin authorization' do
    get '/product_tours'
    assert_response :forbidden
  end

  test 'creates and edits tours, and the notice shows on the page they land on' do
    as_admin!
    post '/product_tours/tours', params: {
      tour: { key: 'invite_team', locale: 'en', status: 'published', title: 'Invite your team',
              description: 'Add your first teammate', action_label: 'Open team', action_url: '/team' }
    }
    created = ProductTours::Tour.find_by!(key: 'invite_team')
    assert_redirected_to "/product_tours/tours/#{created.id}"
    follow_redirect!
    assert_select '.flash.notice', text: 'Tutorial created.'
    assert_select '.breadcrumb', text: /Invite your team/
    assert_equal 'show', dashboard_config['mode']
    assert_equal created.id, dashboard_config['record_id']

    patch "/product_tours/tours/#{created.id}", params: { tour: { status: 'draft', title: 'Invite teammates' } }
    assert_equal 'draft', created.reload.status
    assert_equal 'Invite teammates', created.title
    follow_redirect!
    assert_select '.flash.notice', text: 'Tutorial updated.'
  end

  test 'the list is a shell that dashboard.js fills' do
    as_admin!
    create_tour(title: 'Only in the JSON')

    get '/product_tours', params: { tour_id: 1, status: 'draft' }

    assert_response :ok
    assert_select "a[href='/product_tours/tours/new']", text: 'New product tour'
    assert_select '#pt-inbox:empty'
    assert_select 'script[src^="/product_tours/dashboard.js?v="][nonce]'
    assert_equal 'index', dashboard_config['mode']
    assert_equal '/product_tours/dashboard', dashboard_config['api']
    assert_equal '/product_tours/tours', dashboard_config['index_path']
    assert_equal 'published', dashboard_config['default_status']
    assert_equal 'Draft', dashboard_config.dig('strings', 'statuses', 'draft')
    assert_predicate dashboard_config['csrf_token'], :present?
    assert_not_includes response.body, 'Only in the JSON'

    get '/product_tours/tours', params: { status: 'published', q: 'billing', page: 2 }
    assert_response :ok
    assert_select '#pt-inbox:empty'
  end

  test 'a label cannot close the config block early' do
    as_admin!
    I18n.backend.eager_load! # or loading the files later would undo the override
    I18n.backend.store_translations(:en, product_tours: { dashboard: { empty: '</script><b>' } })

    get '/product_tours'

    assert_equal '</script><b>', dashboard_config.dig('strings', 'empty')
    assert_not_includes response.body, '</script><b>'
  ensure
    I18n.reload!
  end

  test 'a tutorial has a page of its own, and an unknown one is a 404' do
    as_admin!
    tour = create_tour

    get "/product_tours/tours/#{tour.id}"
    assert_response :ok
    assert_select '.breadcrumb a[href="/product_tours/tours"]'
    assert_select '#pt-inbox:empty'

    get '/product_tours/tours/0'
    assert_response :not_found
  end

  test 'loads dashboard assets without inline handlers' do
    as_admin!
    create_tour
    get '/product_tours'

    assert_response :ok
    assert_includes response.body, 'href="/product_tours/dashboard.css?v='
    assert_includes response.body, 'src="/product_tours/dashboard.js?v='
    refute_includes response.body, 'onchange='
    refute_includes response.body, 'onclick='

    get '/product_tours/tours/new'
    assert_select 'h1', text: 'New product tour'
    assert_select '#pt-inbox', count: 0
    assert_select 'script[data-product-tours-dashboard]', count: 0
    assert_includes response.body, 'data-rich-content'
    assert_includes response.body, 'data-rich-command="bold"'
    assert_includes response.body, 'Continue to another tutorial'
    assert_includes response.body, 'automatically adds a Back button'
    assert_includes response.body, 'data-action-tour-select'
    assert_select 'input#tour_locale[disabled][value=en]', count: 1
    assert_select 'select#tour_locale', count: 0
    assert_includes response.body, 'data-video-preview-input'
    assert_select '.field-grid', count: 0
    assert_select 'label[for=tour_key]', text: 'Trigger key'
    assert_select 'label[for=tour_locale]', text: 'Language'
    assert_select 'label[for=tour_status]', text: 'Publication status'
    assert_select 'input[name=video_source][value=url][checked]', count: 1
    assert_select 'input[name=video_source][value=upload]', count: 1
    assert_select '[data-video-source-fields=upload][hidden]', count: 1
    assert_includes response.body, 'data-endpoint="/product_tours/tours/video_preview"'
    refute_includes response.body, 'class="card pad form-card"'
    refute_includes response.body, '<trix-editor'

    get '/product_tours/dashboard.js'
    assert_includes response.body, 'function normalizeKey'
    assert_includes response.body, 'showFirstVideoFrame'
    assert_includes response.body, 'function syncVideoSourcePicker'
    assert_includes response.body, 'SHARED CORE'

    get '/product_tours/dashboard.css'
    assert_includes response.body, '.pt-show .detail-panel { width: 100%; }'
    refute_includes response.body, '.pt-show .detail-panel { max-width:'
  end

  test 'previews supported video URLs for the form' do
    as_admin!

    get '/product_tours/tours/video_preview', params: { url: 'https://cdn.example.test/tutorial.mp4' }

    assert_response :ok
    assert_equal({ 'kind' => 'direct', 'provider' => 'direct',
                   'url' => 'https://cdn.example.test/tutorial.mp4' }, response.parsed_body)

    get '/product_tours/tours/video_preview', params: { url: 'https://example.test/tutorial' }
    assert_response :unprocessable_entity
  end

  test 'creates linked tours and clears the inactive action destination' do
    as_admin!
    destination = create_tour(key: 'invite_team', title: 'Invite your team')

    post '/product_tours/tours', params: {
      action_target: 'tour',
      tour: { key: 'welcome', locale: 'en', status: 'published', title: 'Welcome',
              action_label: '', action_url: '/unused', action_tour_key: destination.key }
    }

    created = ProductTours::Tour.find_by!(key: 'welcome')
    assert_equal destination.key, created.action_tour_key
    assert_nil created.action_url

    get "/product_tours/tours/#{created.id}/edit"
    assert_select 'input[name=action_target][value=tour][checked]'
    assert_select 'select#tour_action_tour_key option[selected][value=invite_team]'

    patch "/product_tours/tours/#{created.id}", params: {
      action_target: 'close', tour: { title: created.title, action_tour_key: destination.key }
    }
    assert_nil created.reload.action_tour_key
  end

  test 'a new tutorial is always in the default locale' do
    as_admin!

    post '/product_tours/tours', params: {
      tour: { key: 'forced_default', locale: 'fr', status: 'draft', title: 'Default language' }
    }

    assert_equal I18n.default_locale.to_s, ProductTours::Tour.find_by!(key: 'forced_default').locale
  end

  test 'saves a poster and captions, and starts a translation without the captions' do
    as_admin!
    post '/product_tours/tours', params: {
      video_source: 'url', action_target: 'close',
      tour: { key: 'captioned', title: 'Captioned', video_url: 'https://cdn.example.test/guide.mp4',
              poster_url: '/guides/poster.webp', captions_url: '/guides/guide.en.vtt' }
    }
    tour = ProductTours::Tour.find_by!(key: 'captioned')
    assert_equal ['/guides/poster.webp', '/guides/guide.en.vtt'], [tour.poster_url, tour.captions_url]

    get "/product_tours/tours/#{tour.id}/edit"
    assert_select "input[name='tour[captions_url]'][value='/guides/guide.en.vtt']"

    post "/product_tours/dashboard/tours/#{tour.id}/add_translation", params: { locale: 'fr' }
    translation = ProductTours::Tour.find_by!(key: 'captioned', locale: 'fr')
    assert_equal '/guides/poster.webp', translation.poster_url
    assert_nil translation.captions_url
  end

  test 'a translation is a draft copy, and its form is where the notice shows' do
    as_admin!
    original = create_tour(description: 'Translate this description')
    original.video.attach(io: StringIO.new('video'), filename: 'guide.webm', content_type: 'video/webm')

    post "/product_tours/dashboard/tours/#{original.id}/add_translation", params: { locale: 'fr' }

    translation = ProductTours::Tour.find_by!(key: original.key, locale: 'fr')
    assert_response :ok
    assert_equal "/product_tours/tours/#{translation.id}/edit", response.parsed_body['url']
    assert translation.draft?
    assert_equal original.title, translation.title
    assert_includes translation.description.to_plain_text, 'Translate this description'
    assert_equal original.video.blob_id, translation.video.blob_id

    get response.parsed_body['url']
    assert_select '.flash.notice', text: 'Translation added as a draft. Translate its content before publishing.'

    get "/product_tours/tours/#{original.id}/edit"
    assert_select 'input#tour_key[disabled]', count: 1
    assert_select 'input#tour_locale[disabled][value=en]', count: 1

    get "/product_tours/tours/#{translation.id}/edit"
    assert_select 'input#tour_key[disabled]', count: 1
    assert_select 'input#tour_locale[disabled][value=fr]', count: 1
  end

  test 'does not purge an upload when an edit fails validation' do
    as_admin!
    tour = create_tour(key: 'uploaded_tour')
    tour.video.attach(io: StringIO.new('video'), filename: 'guide.webm', content_type: 'video/webm')

    patch "/product_tours/tours/#{tour.id}", params: {
      video_source: 'url',
      tour: { key: 'Invalid key', title: tour.title, locale: tour.locale,
              status: tour.status }
    }

    assert_response :unprocessable_entity
    assert tour.reload.uploaded_video?

    patch "/product_tours/tours/#{tour.id}", params: {
      video_source: 'url',
      tour: { key: tour.key, title: tour.title, locale: tour.locale,
              status: tour.status }
    }
    refute tour.reload.uploaded_video?
  end

  test 'keeps only the selected video source' do
    as_admin!
    tour = create_tour(video_url: 'https://cdn.example.test/old.mp4')

    patch "/product_tours/tours/#{tour.id}", params: {
      video_source: 'upload',
      tour: { title: tour.title, video: fake_video }
    }

    assert_redirected_to "/product_tours/tours/#{tour.id}"
    assert tour.reload.uploaded_video?
    assert_nil tour.video_url
  end

  test 'can use a host admin layout' do
    as_admin!
    ProductTours.config.admin_layout = 'host_admin'
    create_tour

    get '/product_tours'
    assert_includes response.body, 'data-host-admin-layout="product_tours"'
  end
end
