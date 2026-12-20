MaxPage::Engine.routes.draw do
  get 'metrics/index', as: :metrics_index

  # Every page (the main one at the root, teams under /pages/:page) has the same set of URLs.
  scope '(pages/:page)', constraints: { page: /[A-Za-z0-9_-]+/ } do
    get 'metrics', to: 'metrics#index', as: :metrics # also serves /metrics.json
    get 'history', to: 'histories#index', as: :history # also serves /history.json

    get 'notifications', to: 'notifications#index', as: :notifications
    get 'service-worker.js', to: 'notifications#service_worker', as: :service_worker_notifications
    get 'notifications/manifest.webmanifest', to: 'notifications#manifest', as: :manifest_notifications
    get 'notifications/icon', to: 'notifications#icon', as: :icon_notifications, defaults: { format: :svg }

    post 'subscriptions', to: 'subscriptions#create', as: :subscriptions
    delete 'subscriptions', to: 'subscriptions#destroy'
    get 'mutes', to: 'mutes#index', as: :mutes
    post 'mutes', to: 'mutes#create'
    delete 'mutes', to: 'mutes#destroy'
    post 'subscriptions/ping', to: 'subscriptions#ping', as: :ping_subscriptions

    root 'metrics#index'
  end
end
