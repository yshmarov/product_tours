# frozen_string_literal: true

require 'test_helper'

class DashboardSystemTest < ApplicationSystemTestCase
  setup do
    ProductTours.config.authorize_admin = ->(_request) { true }
    ActionController::Base.allow_forgery_protection = true
    @tour = create_tour(key: 'billing_setup', title: 'Set up billing')
  end

  teardown { ActionController::Base.allow_forgery_protection = false }

  test 'opening, searching and clearing happen in place, and Back walks through them' do
    create_tour(key: 'invite_team', title: 'Invite your team')
    visit '/product_tours/tours'
    page.execute_script('window.samePage = true')
    assert_selector '.tabs a.active', text: /Published\s+2/
    assert_selector '.tabs a', text: /Draft\s+0/

    click_link 'Set up billing'
    assert_selector '.detail-panel .preview-card > h2', text: 'Set up billing'
    assert_selector '.record-row.active[aria-current]', text: 'Set up billing'
    assert_current_path "/product_tours/tours?tour_id=#{@tour.id}"

    fill_in 'q', with: 'billing_set'
    click_button 'Search'
    assert_no_selector '.record-row', text: 'Invite your team'
    assert_selector '.empty-state'
    assert_selector '.filters a.filters-clear', text: 'Clear'

    click_link 'Clear'
    assert_selector '.record-row', text: 'Invite your team'
    assert_no_selector '.filters a.filters-clear'
    assert_field 'q', with: ''

    page.go_back
    assert_selector '.filters a.filters-clear'
    page.go_back
    assert_selector '.detail-panel .preview-card', text: 'Set up billing'
    assert page.evaluate_script('window.samePage'), 'the page was reloaded'
  end

  test 'the list keeps the markup it always had' do
    create_tour(key: 'french_published', locale: 'fr', title: 'French only')
    create_tour(key: 'a_draft', status: 'draft', title: 'A draft')
    visit '/product_tours'

    assert_selector '.dashboard-shell .dashboard-sidebar .record-list .record-row', count: 1
    assert_no_selector '.record-time'
    assert_no_selector '.filters select'
    assert_no_text 'French only'
    assert_selector '.record-row .badge.status-published', text: 'Published'
    assert_selector '.record-row .record-meta code.key', text: 'billing_setup'
    assert_selector ".record-row .record-side[aria-hidden='true']", text: '→'
    assert_selector 'input[type=search][list=product-tour-key-options]'
    suggestions = all('#product-tour-key-options option', visible: :all).map { |option| option[:value] }
    assert_equal ['billing_setup'], suggestions

    click_link 'Draft'
    assert_selector '.record-row', text: 'A draft'
    assert_equal(['a_draft'], all('#product-tour-key-options option', visible: :all).map { |option| option[:value] })
  end

  test 'a tutorial has the same panel beside the list and on its own, with its title as h2 and h1' do
    other = create_tour(key: 'invite_team', title: 'Invite your team')
    @tour.update!(video_url: 'https://cdn.example.test/guide.mp4', action_tour_key: other.key)

    visit "/product_tours?tour_id=#{@tour.id}"
    assert_selector '.preview-card > h2', text: 'Set up billing'
    assert_no_selector 'h1', text: 'Set up billing'
    assert_selector '.mobile-back a', text: 'All tutorials', visible: :all

    visit "/product_tours/tours/#{@tour.id}"
    assert_selector '.preview-card > h1', text: 'Set up billing'
    assert_selector 'h1', count: 1
    assert_no_selector '.preview-card > h2'
    assert_no_selector '.detail-panel .panel-head'
    assert_selector '.video-preview video[controls][data-video-first-frame]'
    assert_selector '.preview-action .preview-back', text: 'Back'
    assert_selector '.preview-action .button.primary', text: 'Next'
    assert_selector '.details-card dt', text: 'Key'
    assert_selector '.details-card dd code.key', text: 'billing_setup'
    assert_selector '.details-card dd .badge.locale', text: 'en'
    assert_selector '.details-card dd .badge.status-published', text: 'Published'
    assert_selector ".details-card dd a[href='/product_tours/tours/#{other.id}']", text: 'Invite your team'
    assert_selector '.details-card h2', count: 0
    assert_selector ".details-actions a.button.primary[href='/product_tours/tours/#{@tour.id}/edit']", text: 'Edit'
    assert_selector '.details-actions button', text: 'Move to drafts'
    assert_selector '.details-actions button.danger', text: 'Delete'
    assert_selector '.translations-card h2', text: 'Languages'
    assert_selector '.translation-row .badge.locale', text: 'English (en)'
    assert_selector '.translation-form select[name=locale] option[value=ar]', text: 'Arabic (ar)'
    assert_no_selector '.translation-form select[name=locale] option[value=en]'
  end

  test 'publishing and moving to drafts happen in place, on both pages' do
    ["/product_tours?tour_id=#{@tour.id}", "/product_tours/tours/#{@tour.id}"].each do |path|
      @tour.update!(status: 'published')
      visit path
      click_button 'Move to drafts'
      assert_selector '.details-card .badge.status-draft', text: 'Draft'
      assert_selector '.details-actions button.primary', text: 'Publish'
      assert_predicate @tour.reload, :draft?

      click_button 'Publish'
      assert_selector '.details-card .badge.status-published', text: 'Published'
      assert_predicate @tour.reload, :published?
    end

    visit "/product_tours?tour_id=#{@tour.id}"
    click_button 'Move to drafts'
    assert_selector '.tabs a', text: /Draft\s+1/
    assert_no_selector '.record-list .record-row'
    assert_selector '.detail-panel .preview-card', text: 'Set up billing'
  end

  test 'deleting asks first, and a default-language tutorial with translations says why not' do
    visit "/product_tours?tour_id=#{@tour.id}"

    dismiss_confirm('Delete this tutorial?') { click_button 'Delete' }
    assert ProductTours::Tour.exists?(@tour.id)

    translation = create_tour(locale: 'fr', title: 'En français')
    accept_confirm('Delete this tutorial?') { click_button 'Delete' }
    assert_selector '.flash.alert',
                    text: "Delete this tutorial's translations before deleting the default-language tutorial."
    assert ProductTours::Tour.exists?(@tour.id)

    translation.destroy!
    accept_confirm('Delete this tutorial?') { click_button 'Delete' }
    assert_selector '.record-list .empty'
    assert_selector '.empty-state'
    assert_not ProductTours::Tour.exists?(@tour.id)
    assert_current_path '/product_tours/tours'
  end

  test 'deleting from its own page goes back to the list' do
    visit "/product_tours/tours/#{@tour.id}"

    accept_confirm { click_button 'Delete' }

    assert_selector '.record-list .empty'
    assert_current_path '/product_tours/tours'
    assert_not ProductTours::Tour.exists?(@tour.id)
  end

  test 'adding a language goes to its form, with the notice' do
    visit "/product_tours?tour_id=#{@tour.id}"

    select 'French (fr)', from: 'locale'
    click_button 'Add translation'

    assert_selector '.flash.notice', text: 'Translation added as a draft. Translate its content before publishing.'
    translation = ProductTours::Tour.find_by!(key: @tour.key, locale: 'fr')
    assert_current_path "/product_tours/tours/#{translation.id}/edit"
    assert_selector 'form.tour-form'
  end

  test 'adding a language that exists goes to its page, with the notice' do
    translation = create_tour(locale: 'fr', title: 'En français')
    visit "/product_tours/tours/#{@tour.id}"
    assert_selector '.translation-form select'
    page.execute_script("document.querySelector('.translation-form select').innerHTML = '<option value=fr>fr</option>'")

    click_button 'Add translation'

    assert_current_path "/product_tours/tours/#{translation.id}"
    assert_selector '.flash.notice', text: 'That translation already exists.'
    assert_selector '.preview-card > h1', text: 'En français'
  end

  test 'a language opens in place beside the list, and as its own page on a tutorial page' do
    translation = create_tour(locale: 'fr', title: 'En français')

    visit "/product_tours?tour_id=#{@tour.id}"
    within('.translations-card') { click_link 'Open' }
    assert_selector '.preview-card > h2', text: 'En français'
    assert_current_path "/product_tours/tours?tour_id=#{translation.id}"

    visit "/product_tours/tours/#{@tour.id}"
    assert_selector ".translations-card a[href='/product_tours/tours/#{translation.id}']", text: 'Open'
  end

  test 'refreshing video data that cannot be fetched says so beside the button' do
    @tour.update_column(:video_url, 'https://example.test/not-a-video')
    visit "/product_tours?tour_id=#{@tour.id}"

    click_button 'Refresh video data'

    assert_selector '.flash.alert', text: 'Video data could not be fetched. The URL was not changed.'
    assert_selector '.details-card dd', text: 'https://example.test/not-a-video'
  end

  test 'the list picks up new tutorials without losing focus, the open one, or a playing video' do
    @tour.update!(video_url: 'https://cdn.example.test/guide.mp4')
    visit "/product_tours?tour_id=#{@tour.id}"
    assert_selector '.detail-panel video'
    assert_selector '.record-row'
    page.execute_script("window.shown = document.querySelector('.detail-panel video')")
    page.execute_script("document.querySelector('.record-row').focus()")

    create_tour(key: 'just_arrived', title: 'Just arrived')
    page.execute_script("document.dispatchEvent(new Event('visibilitychange'))")

    assert_selector '.record-row', text: 'Just arrived'
    assert_selector '.detail-panel .preview-card', text: 'Set up billing'
    assert page.evaluate_script("document.querySelector('.detail-panel video') === window.shown"),
           'the detail pane was redrawn, which restarts a playing video'
    assert_equal @tour.id.to_s, page.evaluate_script("document.activeElement.getAttribute('data-record-id')")
  end

  test 'a link to a tutorial that is gone shows the list' do
    visit '/product_tours?tour_id=0'

    assert_selector '.empty-state'
    assert_selector '.record-row', text: 'Set up billing'
    assert_current_path '/product_tours/tours'
  end

  # The description is the one field set as HTML; the rest is text.
  test 'a description with a script or an onerror handler does not run' do
    @tour.update!(title: '<b>Bold</b> title', description: <<~HTML)
      <p>Add a <strong>teammate</strong></p>
      <script>document.title = 'owned'</script>
      <img src="x" onerror="document.title = 'owned'">
    HTML

    visit "/product_tours?tour_id=#{@tour.id}"

    assert_selector '.description-preview strong', text: 'teammate'
    assert_no_selector '.description-preview script', visible: :all
    assert_no_selector '.description-preview [onerror]', visible: :all
    assert_selector '.preview-card > h2', text: '<b>Bold</b> title'
    assert_no_selector '.preview-card b'
    assert_equal 'Product tours', page.title
  end

  # Should the server ever send a description it had not sanitised, the script
  # still removes what could run before the description joins the page.
  test 'a description that was not sanitised still does not run' do
    @tour.update!(description: '<p>Add a teammate</p>')
    visit '/product_tours'
    page.execute_script(<<~JS)
      var original = window.fetch;
      window.fetch = function (url, options) {
        return original(url, options).then(function (response) {
          if (!/dashboard\\/tours\\/\\d+$/.test(url)) return response;
          return response.json().then(function (data) {
            data.tour.description_html = '<p>safe</p><img src=x onerror="document.title=\\'owned\\'">' +
              '<script>document.title="owned"<\\/script><a href="javascript:document.title=1">link</a>';
            return new Response(JSON.stringify(data), { headers: { 'Content-Type': 'application/json' } });
          });
        });
      };
    JS

    click_link 'Set up billing'

    assert_selector '.description-preview p', text: 'safe'
    assert_no_selector '.description-preview script', visible: :all
    assert_no_selector '.description-preview [onerror]', visible: :all
    assert_no_selector '.description-preview a[href^=javascript]'
    page.evaluate_async_script('var done = arguments[0]; setTimeout(done, 300)')
    assert_equal 'Product tours', page.title
  end

  # Turbo Drive restores a page from its cache already drawn, then runs the
  # body's scripts again.
  test 'running again on a page that is already drawn does not double it' do
    visit '/product_tours'
    assert_selector '.record-row', count: 1

    page.execute_script(<<~JS)
      var script = document.createElement('script');
      script.src = document.querySelector('script[src*="dashboard.js"]').src;
      document.body.appendChild(script);
      script.onload = function () { window.ranAgain = true; };
    JS
    assert page.evaluate_async_script(<<~JS)
      var done = arguments[0];
      setInterval(function () { if (window.ranAgain) done(true); }, 20);
    JS

    assert_selector '.dashboard-shell', count: 1
    assert_selector '.record-row', count: 1
  end

  test 'an expired CSRF token reloads the page once' do
    visit "/product_tours/tours/#{@tour.id}"
    assert_selector '.details-actions'
    page.execute_script("document.body.setAttribute('data-stale', '')")
    page.driver.browser.manage.delete_all_cookies

    click_button 'Move to drafts'
    assert_no_selector 'body[data-stale]'
    assert_selector '.details-card .badge.status-published'

    click_button 'Move to drafts'
    assert_selector '.details-card .badge.status-draft'
  end

  test 'the new and edit forms keep their helpers, and need no inbox' do
    visit '/product_tours/tours/new'
    assert_no_selector '#pt-inbox', visible: :all
    fill_in 'tour_key', with: 'Billing  Setup!'
    find('#tour_title').click
    assert_field 'tour_key', with: 'billing_setup'
    assert_selector "[data-video-source-fields='upload']", visible: :hidden

    visit "/product_tours/tours/#{@tour.id}/edit"
    assert_selector 'form.tour-form'
    assert_field 'tour_title', with: 'Set up billing'
  end
end
