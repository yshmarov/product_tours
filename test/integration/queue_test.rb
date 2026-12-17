# frozen_string_literal: true

require 'test_helper'

# The dashboard's JSON: what dashboard.js reads and writes.
class QueueTest < ActionDispatch::IntegrationTest
  setup { as_admin! }

  def queue(**params)
    get '/product_tours/dashboard/tours', params: params
    assert_response :ok
    response.parsed_body
  end

  def keys(**) = queue(**)['tours'].map { |row| row['key'] }

  def show_tour(tour)
    get "/product_tours/dashboard/tours/#{tour.id}"
    assert_response :ok
    response.parsed_body['tour']
  end

  def token
    get '/product_tours/dashboard/tours/token'
    response.parsed_body['token']
  end

  test 'every endpoint is behind authorize_admin' do
    tour = create_tour
    ProductTours.config.authorize_admin = ->(_request) { false }
    path = "/product_tours/dashboard/tours/#{tour.id}"

    [[:get, '/product_tours/dashboard/tours'], [:get, '/product_tours/dashboard/tours/token'], [:get, path],
     [:delete, path], [:patch, "#{path}/publish"], [:patch, "#{path}/unpublish"],
     [:post, "#{path}/refresh_video_metadata"], [:post, "#{path}/add_translation"]].each do |verb, url|
      public_send(verb, url)
      assert_response :forbidden, "#{verb} #{url}"
    end
    assert ProductTours::Tour.exists?(tour.id)
  end

  test 'lists published tutorials with a count for every status, in the default locale only' do
    create_tour(key: 'english_published', title: 'Set up billing')
    create_tour(key: 'french_published', locale: 'fr', title: 'French only')
    create_tour(key: 'english_draft', status: 'draft')

    data = queue

    assert_equal 'published', data['status']
    assert_equal({ 'published' => 1, 'draft' => 1 }, data['counts'])
    assert_equal %w[published draft], data['counts'].keys
    assert_equal ProductTours::Tour::DASHBOARD_STATUSES, data['counts'].keys
    row = data['tours'].sole
    assert_equal ['english_published', 'Set up billing', 'published', nil],
                 row.values_at('key', 'title', 'status', 'provider')
    # The key suggestions follow the tab, and the default locale.
    assert_equal ['english_published'], data['keys']
    assert_equal ['english_draft'], queue(status: 'draft')['keys']
  end

  test 'a row says which video provider it plays' do
    create_tour(key: 'embedded', video_url: 'https://www.youtube.com/watch?v=dQw4w9WgXcQ')

    row = queue['tours'].sole

    assert_equal %w[youtube Youtube], row.values_at('provider', 'provider_label')
  end

  test 'searches the key, case-insensitively, and treats LIKE wildcards literally' do
    create_tour(key: 'billing_setup')
    create_tour(key: 'billing2setup')
    create_tour(key: 'invite_team')

    assert_equal %w[invite_team billing2setup billing_setup].sort, keys.sort
    assert_equal ['billing_setup'], keys(q: 'BILLING_SETUP')
    assert_equal ['billing_setup'], keys(q: ' billing_ ')
    assert_equal [], keys(q: '%')
    assert_equal 'billing_', queue(q: ' billing_ ')['query']
    assert_nil queue['query']
  end

  test 'an unknown status or page falls back instead of failing' do
    create_tour

    assert_equal ['billing_setup'], keys(status: 'nope', page: '-3')
  end

  test 'pages through the list' do
    51.times { |n| create_tour(key: "tour_#{n}") }

    assert_equal [50, true], [queue['tours'].size, queue['more']]
    assert_equal [['tour_0'], false], [keys(page: 2), queue(page: 2)['more']]
  end

  test 'one tutorial comes with everything its panel shows' do
    next_tour = create_tour(key: 'next_one', title: 'The next one')
    tour = create_tour(key: 'welcome', title: 'Welcome', video_url: 'https://cdn.example.test/guide.mp4',
                       poster_url: '/poster.webp', captions_url: '/guide.vtt', action_tour_key: next_tour.key,
                       action_label: '')

    data = show_tour(tour)

    assert_equal ['welcome', 'Welcome', 'en', 'published', "/product_tours/tours/#{tour.id}",
                  "/product_tours/tours/#{tour.id}/edit"],
                 data.values_at('key', 'title', 'locale', 'status', 'path', 'edit_path')
    assert_equal({ 'kind' => 'direct', 'provider' => 'direct', 'url' => 'https://cdn.example.test/guide.mp4',
                   'thumbnail_url' => nil }, data['video'])
    assert_equal ['Next', true, 'next_one', '/poster.webp', '/guide.vtt'],
                 data.values_at('action_label', 'has_back', 'action_tour_key', 'poster_url', 'captions_url')
    assert_equal({ 'title' => 'The next one', 'path' => "/product_tours/tours/#{next_tour.id}" }, data['next_tour'])
    assert_equal ['English (en)'], data['translations'].pluck('name')
    assert_equal [true, true, "/product_tours/tours/#{tour.id}"],
                 data['translations'].first.values_at('current', 'default', 'path')
    assert_includes data['missing_locales'], { 'value' => 'ar', 'label' => 'Arabic (ar)' }
    assert_not_includes data['missing_locales'].pluck('value'), 'en'
  end

  test 'an uploaded video is served by the gated media route' do
    tour = create_tour
    tour.video.attach(io: StringIO.new('video'), filename: 'guide.webm', content_type: 'video/webm')

    data = show_tour(tour)

    assert_equal ['upload', "/product_tours/media/#{tour.id}"], data['video'].values_at('kind', 'url')
  end

  # The one field the dashboard sets as HTML: Action Text's own sanitised
  # rendering, so nothing in it can run.
  test 'a description comes as sanitised HTML' do
    tour = create_tour(description: '<p>Add a <strong>teammate</strong></p>' \
                                    '<script>alert(1)</script><img src=x onerror="alert(2)">')

    html = show_tour(tour)['description_html']

    assert_includes html, '<strong>teammate</strong>'
    assert_not_includes html, '<script'
    assert_not_includes html, 'onerror'
    assert_nil show_tour(create_tour(key: 'plain'))['description_html']
  end

  test 'an unknown id is a JSON 404' do
    get '/product_tours/dashboard/tours/0'

    assert_response :not_found
    assert_equal ['Not found'], response.parsed_body['errors']
  end

  test 'publishes and unpublishes' do
    tour = create_tour(status: 'draft')

    patch "/product_tours/dashboard/tours/#{tour.id}/publish"

    assert_response :ok
    assert_equal 'published', response.parsed_body.dig('tour', 'status')
    assert_predicate tour.reload, :published?

    patch "/product_tours/dashboard/tours/#{tour.id}/unpublish"

    assert_equal 'draft', response.parsed_body.dig('tour', 'status')
    assert_predicate tour.reload, :draft?
  end

  test 'deletes a tutorial' do
    tour = create_tour

    delete "/product_tours/dashboard/tours/#{tour.id}"

    assert_response :no_content
    assert_not ProductTours::Tour.exists?(tour.id)
  end

  test 'refuses to delete the default-language tutorial while it has translations' do
    original = create_tour
    translation = create_tour(locale: 'fr', title: 'En français')

    delete "/product_tours/dashboard/tours/#{original.id}"

    assert_response :unprocessable_entity
    assert_equal ["Delete this tutorial's translations before deleting the default-language tutorial."],
                 response.parsed_body['errors']
    assert ProductTours::Tour.exists?(original.id)

    delete "/product_tours/dashboard/tours/#{translation.id}"
    assert_response :no_content
    delete "/product_tours/dashboard/tours/#{original.id}"
    assert_response :no_content
  end

  test 'refreshes the video data, and says when it cannot' do
    tour = create_tour(video_url: 'https://cdn.example.test/guide.mp4')
    tour.update_column(:video_metadata, { 'provider_title' => 'Old' })

    post "/product_tours/dashboard/tours/#{tour.id}/refresh_video_metadata"

    assert_response :ok
    assert_equal tour.reload.video_metadata, JSON.parse(response.parsed_body.dig('tour', 'video_metadata'))

    tour.update_column(:video_url, nil)
    post "/product_tours/dashboard/tours/#{tour.id}/refresh_video_metadata"

    assert_response :unprocessable_entity
    assert_equal ['Video data could not be fetched. The URL was not changed.'], response.parsed_body['errors']
  end

  test 'refuses a translation into the tutorial\'s own or an unknown language' do
    tour = create_tour

    ['en', 'xx', ''].each do |locale|
      post "/product_tours/dashboard/tours/#{tour.id}/add_translation", params: { locale: locale }

      assert_response :unprocessable_entity, locale
      assert_equal ['Choose another available language.'], response.parsed_body['errors']
    end
    assert_equal 1, ProductTours::Tour.count
  end

  test 'a translation that exists is answered with its page, and a notice there' do
    original = create_tour
    existing = create_tour(locale: 'fr')

    post "/product_tours/dashboard/tours/#{original.id}/add_translation", params: { locale: 'fr' }

    assert_response :ok
    assert_equal "/product_tours/tours/#{existing.id}", response.parsed_body['url']
    assert_equal 2, ProductTours::Tour.count

    get response.parsed_body['url']
    assert_select '.flash.notice', text: 'That translation already exists.'
  end

  test 'a translation drops a next tutorial that its language lacks' do
    next_tour = create_tour(key: 'next_one')
    tour = create_tour(key: 'welcome', action_tour_key: next_tour.key)

    post "/product_tours/dashboard/tours/#{tour.id}/add_translation", params: { locale: 'fr' }

    assert_nil ProductTours::Tour.find_by!(key: 'welcome', locale: 'fr').action_tour_key
  end

  test 'the token moves with anything the list shows' do
    tour = create_tour
    tokens = [token]
    create_tour(key: 'another')
    tokens << token
    tour.update!(status: 'draft', updated_at: 1.minute.from_now)
    tokens << token
    tour.destroy!
    tokens << token

    assert_equal tokens.uniq, tokens
    assert_equal token, queue['token']
  end

  test 'writes need the CSRF token' do
    tour = create_tour
    ActionController::Base.allow_forgery_protection = true

    delete "/product_tours/dashboard/tours/#{tour.id}"

    assert_response :unprocessable_entity
    assert ProductTours::Tour.exists?(tour.id)

    get '/product_tours'
    csrf = JSON.parse(css_select('script[data-product-tours-dashboard]').first.text)['csrf_token']
    delete "/product_tours/dashboard/tours/#{tour.id}", headers: { 'X-CSRF-Token' => csrf }

    assert_response :no_content
  ensure
    ActionController::Base.allow_forgery_protection = false
  end
end
