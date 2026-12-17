# frozen_string_literal: true

ProductTours::Engine.routes.draw do
  get 'widget.js', to: 'widgets#show', as: :widget_script
  get 'dashboard.js', to: 'widgets#dashboard', as: :dashboard_script
  get 'dashboard.css', to: 'widgets#dashboard_stylesheet', as: :dashboard_stylesheet

  scope :widget, as: :widget do
    get :tour, to: 'interactions#resolve'
    post :signal, to: 'interactions#signal'
  end

  # No `id: /\d+/` constraint: it made this route bigint-only, which forced the
  # table to be bigint too, and a uuid-keyed host could then never attach a video
  # (its active_storage_attachments.record_id is a uuid column). Every
  # fixed-name route above is declared first, so ordering already disambiguates.
  get 'media/:id', to: 'media#show', as: :media

  # The forms and the two pages around them. The list and a tutorial's page are
  # shells that dashboard.js fills from the JSON below.
  resources :tours, only: %i[index show new create edit update] do
    get :video_preview, on: :collection
  end

  # The dashboard's JSON (QueueController): every read and write the list and a
  # tutorial's page make. dashboard.js draws those two pages from it.
  scope :dashboard, as: :dashboard do
    get 'tours/token', to: 'queue#token', as: :token
    resources :tours, controller: 'queue', only: %i[index show destroy] do
      member do
        post :refresh_video_metadata
        post :add_translation
        patch :publish
        patch :unpublish
      end
    end
  end

  root to: 'tours#index'
end
