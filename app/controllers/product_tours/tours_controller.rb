# frozen_string_literal: true

module ProductTours
  # The dashboard's pages. The list and a tutorial's page render a shell — the
  # host or gem layout, the dashboard's assets and a config block — that
  # dashboard.js fills from QueueController, which does every read and write
  # they make. The forms stay here, server-rendered.
  class ToursController < DashboardController
    before_action :set_tour, only: %i[show edit update]
    before_action :load_linkable_tours, only: %i[new create edit update]

    # ?tour_id= selects one beside the list.
    def index; end

    # 404s here, before any JavaScript runs, for an id that does not exist.
    def show; end

    def new
      @tour = Tour.new(locale: default_locale)
    end

    def create
      @tour = Tour.new(tour_attributes.merge(locale: default_locale))
      if @tour.save
        redirect_to tour_path(@tour), notice: t('product_tours.dashboard.created', default: 'Tutorial created.')
      else
        render :new, status: :unprocessable_entity
      end
    end

    def edit; end

    def update
      if @tour.update(tour_attributes)
        remove_uploaded_video if remove_uploaded_video?
        redirect_to tour_path(@tour), notice: t('product_tours.dashboard.updated', default: 'Tutorial updated.')
      else
        render :edit, status: :unprocessable_entity
      end
    end

    def video_preview
      resolved = VideoResolver.resolve(params[:url])
      unless resolved
        render json: { error: t('product_tours.dashboard.video_invalid', default: 'Enter a supported video URL.') },
               status: :unprocessable_entity
        return
      end

      metadata = VideoMetadata.fetch(params[:url])
      render json: {
        kind: resolved.kind,
        provider: resolved.provider,
        url: resolved.url,
        title: metadata['provider_title'],
        thumbnail_url: metadata['thumbnail_url']
      }.compact
    end

    private

    def set_tour
      @tour = Tour.find(params[:id])
    end

    def tour_params
      permitted = %i[key status title video_url action_label action_url action_tour_key]
      permitted << :description if Tour.description_supported?
      permitted << :video if Tour.video_upload_supported?
      permitted << :poster_url if Tour.poster_supported?
      permitted << :captions_url if Tour.captions_supported?
      params.require(:tour).permit(*permitted)
    end

    def tour_attributes
      attributes = tour_params
      attributes.delete(:key) if identity_locked?
      case params[:video_source]
      when 'url'
        attributes.delete(:video)
      when 'upload'
        attributes[:video_url] = nil
      end
      case params[:action_target]
      when 'close'
        attributes[:action_url] = nil
        attributes[:action_tour_key] = nil
      when 'url'
        attributes[:action_tour_key] = nil
      when 'tour'
        attributes[:action_url] = nil
      end
      attributes
    end

    def load_linkable_tours
      @linkable_tours = Tour.where.not(id: @tour&.id).order(:locale, :title, :key)
                            .select(:id, :key, :locale, :status, :title)
      @identity_locked = identity_locked?
    end

    def identity_locked?
      @tour&.persisted? &&
        (!default_locale_tour?(@tour) || translations_for(@tour).where.not(id: @tour.id).exists?)
    end

    def remove_uploaded_video?
      params[:video_source] == 'url' && @tour.uploaded_video?
    end

    def remove_uploaded_video
      @tour.video.purge if @tour.uploaded_video?
    end
  end
end
