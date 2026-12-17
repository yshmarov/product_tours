# frozen_string_literal: true

module ProductTours
  # The dashboard as JSON: every read and write its list and tutorial pages
  # make, for dashboard.js. Gated by config.authorize_admin. A refused change
  # is a 422 with { errors: [...] }, never a redirect with a flash.
  #
  # Inherits DashboardController, so a host's base_controller_class and its
  # CSRF setup apply here too. Writes need the X-CSRF-Token header.
  class QueueController < DashboardController
    PER_PAGE = 50

    before_action :set_tour, except: %i[index token]

    # GET dashboard/tours?status=&q=&page=
    def index
      status = Tour::DASHBOARD_STATUSES.include?(params[:status]) ? params[:status] : Tour::DASHBOARD_STATUSES.first
      query = params[:q].to_s.strip.presence
      page = params[:page].to_i.clamp(1, 1_000_000)
      listed = Tour.where(status: status, locale: default_locale)
      rows = filtered(tours_with_video.newest_first.where(status: status, locale: default_locale), query)
             .offset((page - 1) * PER_PAGE).limit(PER_PAGE + 1).to_a
      counts = Tour.where(locale: default_locale).group(:status).count

      render json: {
        status: status,
        query: query,
        counts: Tour::DASHBOARD_STATUSES.index_with { |name| counts.fetch(name, 0) },
        keys: listed.distinct.order(:key).pluck(:key),
        page: page,
        more: rows.size > PER_PAGE,
        token: queue_token,
        tours: rows.first(PER_PAGE).map { |tour| row_json(tour) }
      }
    end

    # GET dashboard/tours/token — cheap: changes whenever the list would.
    def token
      render json: { token: queue_token }
    end

    # GET dashboard/tours/:id
    def show
      render_tour
    end

    # PATCH dashboard/tours/:id/publish
    def publish
      @tour.update!(status: 'published')
      render_tour
    rescue ActiveRecord::RecordInvalid => e
      refuse(e.record.errors.full_messages)
    end

    # PATCH dashboard/tours/:id/unpublish
    def unpublish
      @tour.update!(status: 'draft')
      render_tour
    rescue ActiveRecord::RecordInvalid => e
      refuse(e.record.errors.full_messages)
    end

    # DELETE dashboard/tours/:id
    def destroy
      if default_locale_tour?(@tour) && translations_for(@tour).where.not(id: @tour.id).exists?
        return refuse([t('product_tours.dashboard.delete_translations_first',
                         default: 'Delete this tutorial\'s translations before deleting the ' \
                                  'default-language tutorial.')])
      end

      @tour.destroy!
      head :no_content
    end

    # POST dashboard/tours/:id/refresh_video_metadata
    def refresh_video_metadata
      metadata = VideoMetadata.fetch(@tour.video_url)
      if metadata.blank?
        return refuse([t('product_tours.dashboard.metadata_failed',
                         default: 'Video data could not be fetched. The URL was not changed.')])
      end

      @tour.update!(video_metadata: @tour.video_metadata.to_h.merge(metadata))
      render_tour
    rescue ActiveRecord::RecordInvalid => e
      refuse(e.record.errors.full_messages)
    end

    # POST dashboard/tours/:id/add_translation — locale. Answers with the page
    # to go to, which is a server-rendered one, so the notice rides the flash:
    # the translation's form for a new one, the tutorial's page for one that
    # was there already.
    def add_translation
      locale = params[:locale].to_s
      unless available_locales.include?(locale) && locale != @tour.locale
        return refuse([t('product_tours.dashboard.translation_locale_invalid',
                         default: 'Choose another available language.')])
      end

      existing = Tour.find_by(locale: locale, key: @tour.key)
      if existing
        flash[:notice] = t('product_tours.dashboard.translation_exists', default: 'That translation already exists.')
        return render json: { url: tour_path(existing) }
      end

      translation = translate_into(locale)
      flash[:notice] = t('product_tours.dashboard.translation_added',
                         default: 'Translation added as a draft. Translate its content before publishing.')
      render json: { url: edit_tour_path(translation) }
    rescue ActiveRecord::RecordInvalid => e
      refuse(e.record.errors.full_messages)
    end

    private

    def set_tour
      @tour = tours_with_video.find_by(id: params[:id])
      render json: { errors: ['Not found'] }, status: :not_found unless @tour
    end

    def tours_with_video
      Tour.video_upload_supported? ? Tour.with_attached_video : Tour.all
    end

    def refuse(messages)
      render json: { errors: messages }, status: :unprocessable_entity
    end

    def render_tour
      render json: { tour: tour_json(@tour) }
    end

    def filtered(scope, query)
      return scope unless query

      # The explicit ESCAPE makes the sanitized backslash escapes work on
      # SQLite, which has no default LIKE escape character: without it a key
      # with an underscore, which is nearly every key, finds nothing.
      scope.where("LOWER(key) LIKE ? ESCAPE '\\'", "%#{Tour.sanitize_sql_like(query.downcase)}%")
    end

    # Changes with every new, edited or deleted tutorial the list shows.
    def queue_token
      listed = Tour.where(locale: default_locale)
      [listed.count, listed.maximum(:updated_at)&.to_f].join('-')
    end

    # A copy of the tutorial (its default-language one, when this is not) in
    # another language, as a draft to translate.
    def translate_into(locale)
      source = translations_for(@tour).find_by(locale: default_locale) || @tour
      translation = source.dup
      translation.locale = locale
      translation.status = 'draft'
      translation.captions_url = nil if Tour.captions_supported?
      if translation.action_tour_key.present? &&
         !Tour.exists?(locale: locale, key: translation.action_tour_key)
        translation.action_tour_key = nil
      end
      translation.save!
      if Tour.description_supported? && source.description.present?
        translation.update!(description: source.description.body)
      end
      translation.video.attach(source.video.blob) if source.uploaded_video?
      translation
    end

    # One row of the list.
    def row_json(tour)
      provider = tour.resolved_video&.dig(:provider)
      { id: tour.id, key: tour.key, title: tour.title, status: tour.status,
        provider: provider, provider_label: provider&.humanize }
    end

    def tour_json(tour)
      video = tour.resolved_video
      translations = translations_for(tour).order(:locale).to_a
      target = tour.action_tour

      {
        id: tour.id,
        key: tour.key,
        title: tour.title,
        locale: tour.locale,
        status: tour.status,
        path: tour_path(tour),
        edit_path: edit_tour_path(tour),
        video: video && video_json(tour, video),
        # Action Text's own rendering of the description, sanitised: the one
        # field the dashboard sets as HTML (see descriptionPreview).
        description_html: (tour.description.to_s if Tour.description_supported? && tour.description.present?),
        video_url: tour.video_url.presence,
        poster_url: tour.poster_url.presence,
        captions_url: tour.captions_url.presence,
        action_label: tour.action_label.presence || action_default_label(tour),
        action_url: tour.action_url.presence,
        action_tour_key: tour.action_tour_key.presence,
        has_back: tour.action_tour_key.present?,
        next_tour: target && { title: target.title, path: tour_path(target) },
        video_metadata: (JSON.pretty_generate(tour.video_metadata) if tour.video_metadata.present?),
        translations: translations.map { |translation| translation_json(translation, tour) },
        missing_locales: (available_locales - translations.map(&:locale)).map do |locale|
          { value: locale, label: helpers.product_tours_locale_name(locale) }
        end
      }
    end

    def action_default_label(tour)
      if tour.action_tour_key.present?
        t('product_tours.next', default: 'Next')
      else
        t('product_tours.done', default: 'Done')
      end
    end

    def video_json(tour, video)
      { kind: video[:kind], provider: video[:provider],
        url: tour.uploaded_video? ? media_path(tour) : video[:url],
        thumbnail_url: video[:thumbnail_url].presence }
    end

    def translation_json(translation, tour)
      { id: translation.id, locale: translation.locale, name: helpers.product_tours_locale_name(translation.locale),
        status: translation.status, default: translation.locale == I18n.default_locale.to_s,
        current: translation.id == tour.id, path: tour_path(translation) }
    end
  end
end
