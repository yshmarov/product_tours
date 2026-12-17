# frozen_string_literal: true

require 'test_helper'
require 'open3'
require 'tmpdir'

# base_controller_class is read once, when DashboardController loads, so a page
# under a host's controller needs a process of its own to render in. A host
# base controller does not include the engine's helpers by itself: the list's
# page, the forms and the JSON each need them named.
class HostBaseControllerTest < ActiveSupport::TestCase
  SCRIPT = <<~RUBY
    require 'test_helper'
    ProductTours.config.base_controller_class = 'HostAdminBaseController'
    ProductTours::ToursController
    ProductTours::QueueController

    class HostedDashboardTest < ActionDispatch::IntegrationTest
      test 'every page renders under the host controller' do
        ProductTours.config.authorize_admin = ->(_request) { true }
        tour = ProductTours::Tour.create!(key: 'welcome', locale: 'en', title: 'Welcome')

        ['/product_tours/dashboard/tours', "/product_tours/dashboard/tours/\#{tour.id}",
         '/product_tours/dashboard/tours/token', '/product_tours', "/product_tours/tours/\#{tour.id}",
         '/product_tours/tours/new', "/product_tours/tours/\#{tour.id}/edit"].each do |path|
          get path
          assert_response :ok, path
        end
        get '/product_tours'
        assert_includes response.body, 'data-host-admin-layout'
        assert_includes response.body, 'data-product-tours-dashboard'
        assert_equal HostAdminBaseController, ProductTours::DashboardController.superclass

        get "/product_tours/dashboard/tours/\#{tour.id}"
        assert_equal 'English (en)', response.parsed_body.dig('tour', 'translations', 0, 'name')
      end
    end
  RUBY

  test 'the dashboard renders when it inherits a host base controller' do
    root = File.expand_path('../..', __dir__)
    # A database of its own: test_helper recreates the tables, which would pull
    # them out from under the tests in this process.
    Dir.mktmpdir do |dir|
      output, status = Open3.capture2e({ 'DATABASE_URL' => "sqlite3:#{dir}/test.sqlite3" }, Gem.ruby,
                                       "-I#{root}/test", "-I#{root}/lib", '-e', SCRIPT, chdir: root)

      assert_predicate status, :success?, output
    end
  end
end
