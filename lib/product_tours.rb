# frozen_string_literal: true

require 'product_tours/version'
require 'product_tours/configuration'
require 'product_tours/ractor_support'
require 'product_tours/errors'
require 'product_tours/video_resolver'
require 'product_tours/video_metadata'
require 'product_tours/content_security_policy'
require 'product_tours/widget'
require 'product_tours/widget_helper'
require 'product_tours/seeds'
require 'product_tours/engine'

module ProductTours
  class << self
    def config
      @config ||= Configuration.new
    end

    def configure
      yield config
    end

    def enabled?(request)
      !!config.enabled.call(request)
    end

    # Whether a trigger for this key would open a tutorial for this request.
    # Check it before rendering a trigger that should fall back to something
    # else, since a trigger that does not resolve raises in development.
    def available?(key, request)
      key = key.to_s
      return false unless enabled?(request) && key.match?(Tour::KEY_FORMAT)

      Tour.resolve(key, locale: locale(request))&.published? == true
    end

    # The class ProductTours::DashboardController inherits from. Resolved on
    # every call rather than memoized, so a host that reassigns
    # base_controller_class in a reloadable initializer is not pinned to a
    # stale, unloaded constant.
    def base_controller
      config.base_controller_class.to_s.constantize
    end

    def admin?(request)
      !!config.authorize_admin.call(request)
    end

    def locale(_request = nil)
      I18n.locale.to_s.presence || I18n.default_locale.to_s
    end
  end
end
