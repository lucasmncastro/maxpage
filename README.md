# 🐶 Max, your app's best friend!

__Max Page__ sniffs metrics in your app to check if is everything right.

![ "MaxPage Example (code and generated page)"](./docs/print.png?raw=true)

In other words, it's a [Ruby on Rails](https://github.com/rails/rails) engine to create "status pages" for your project.

__Max__ is similiar to what [GitHub](https://www.githubstatus.com/), [Heroku](https://status.heroku.com/), [Atlassian](https://status.atlassian.com/) and others do to keep their users noticed about the operational status. However, __Max__ it's much more about the apps's data than its infrastructure. If you would like something to keep a history of incidents, subscriptions, and integrations with external, try specific tools like [StatusPage](https://www.atlassian.com/software/statuspage).

__Max get together your app's metrics, in a single page.__

For metrics, I mean some numbers and verifications that help us to understand if the app is running fine as a whole. They are not necessarily infrastructure checks.

Examples of metrics:

1. Check health of internal and external services;
2. Number of users registered last 24h;
3. Number of clients that are using the key features;
4. Size of internal queue processing services;
5. Nodes we are consuming in the Kubernetes cluster.

## Installation

Install the `maxpage` gem in your Rails app by using `bundle`:

```bash
$ bundle add maxpage
```

After that, add the configuration file `config/initializers/maxpage.rb` to start creating your metrics, like the following code:

```ruby
MaxPage.setup do
  metric 'Users registered last 24h' do
    User.where("created_at > ?", 24.hours.ago).count
  end
end
```

Mount the route for the status page in `config/routes.rb`:

```ruby
  mount MaxPage::Engine => "/status"
```

In that case, we are going to accces the page using the `/status` path: [http://localhost:3000/status](http://localhost:3000/status).

You can use __Max__ exclusively to monitor other apps and services. In that case consider to use only `/` instead `/status` to mount the `MaxPage` engine, as your Rails application would not need other routes.

## Usage

To set up `MaxPage` all we need is to create an initializer file to define metrics.

Before do it, let's establish some concepts:
* A `metric` is anything you want to monitor;
* A `metric` has a `name` and a `block` of code;
* The `block`'s result will be presented in the page;
* The `block`'s result can be verified to produce an __warning__ or __success__ message;

Let's to an example!

```ruby
MaxPage.setup do
  metric 'Users registered last 24h' do
    User.where("created_at > ?", 24.hours.ago).count
  end
end
```

In the above code we have a metric named "User registered last 24h", with a block code that count in the database the users registed last 24h, using `ActiveRecord`.

__⚠️ Important:__ The configuration is automatically loaded after Rails initialization, so you can safely use your models and application code in the metric blocks. However, as with any initializer, you __MUST__ restart the Rails server to see changes after modifying the configuration file.

### The option `verify`

Let's say that usually I have 30 new users per day in my app.

I would like to know when this number is less than 20, what means something wrong is happening.

So, we are going to add the `verify` option to check this metric status:

```ruby
MaxPage.setup do
  metric 'Users registered >= 20 ', verify: { min: 20 } do
    User.where("created_at > ?", 24.hours.ago).count
  end
end
```

Alternatively, we could use `verify: true`:

```ruby
MaxPage.setup do
  metric 'Users registered last 24h is more than 20', verify: true do
    User.where("created_at > ?", 24.hours.ago).count > 20
  end
end
```

Observe that when we use `verify: true`, it's expected the metric returns `true`. The page shows
a check icon (✅) if this condition is satisfied, otherwise, it shows a warning icon (⚠️).

At mostly, when I am checking numbers, I prefer to use verify with `min` or `max`.

### Warning and success messages

On top of the page, Max print a message accordling the verifications.

If all the metrics have their verify satisfied, the `success message` is printed.
Otherwise, we see the `warning message`.

Remember that the `verify` is not a required option, therefore if it is not defined we consider the metric is always __Okay__ to the overall verification.

We can change these messages. In the following code I translated them to Portuguese:

```ruby
MaxPage.setup do
  success_message 'Tudo certo!'
  warning_message 'Ops, tem algo de errado.'

  metric 'Usuários cadastrados nas últimas 24 horas', verify: { min: 20 } do
    User.where("created_at > ?", 24.hours.ago).count
  end
end
```

### Groups of metrics

It's possible to create group of metrics just to organize them.

We can do it as the following code:

```ruby
MaxPage.setup do
  group 'Application data' do
    metric 'User registered last 24h' do
      # ...
    end

    # ...
  end

  group 'Internal services status' do
    metric 'ElasticSearch is up' do
      # ...
    end

    metric 'Redis is up' do
      # ...
    end
  end
end
```

### Authentications and Authorizations

Sometimes our page presents sensible data that could't be published to everyone.

Thinking of this, we can use the `before_action` option to  define authentication and authorization rules.

Example:

```ruby
MaxPage.setup do
  before_action do
    authenticate_user!
  end

  # ... 
end
```

The `before_action` block will be evaluated in `before_action` callback, using the controller scope.
This is why you can use methods like `authenticate_<resource_name>!` from [Devise](https://github.com/heartcombo/devise) and `authorize` from [Pundit](https://github.com/varvet/pundit).

### Email notifications

MaxPage can send email notifications with the status of your metrics. This is useful for automated monitoring and alerting.

#### Configuration

Configure email settings in your initializer:

```ruby
MaxPage.setup do
  email_to 'admin@example.com'                    # Recipient email (required)
  email_from 'noreply@example.com'                # Sender email (optional, defaults to 'noreply@maxpage.local')
  email_send_on :only_failures                    # When to send: :always, :only_failures, or :never
  
  metric 'Users registered last 24h', verify: { min: 20 } do
    User.where("created_at > ?", 24.hours.ago).count
  end
end
```

**Email configuration options:**

- `email_to(email)` - Sets the recipient email address. You can also use the `MAXPAGE_EMAIL_TO` environment variable.
- `email_from(email)` - Sets the sender email address. You can also use the `MAXPAGE_EMAIL_FROM` environment variable. Defaults to `'noreply@maxpage.local'`.
- `email_send_on(symbol)` - Controls when emails are sent:
  - `:always` - Send email every time the task runs, regardless of metric status
  - `:only_failures` - Send email only when there are metrics with problems (default)
  - `:never` - Never send emails

#### Using environment variables

You can also configure email settings using environment variables:

```bash
export MAXPAGE_EMAIL_TO="admin@example.com"
export MAXPAGE_EMAIL_FROM="noreply@example.com"
```

#### Running the status check

Use the rake task to check all metrics and send email notifications:

```bash
rake maxpage:check
```

The task will:
1. Execute all configured metrics
2. Identify metrics with problems (those with `verify` that are not `ok?`)
3. Send an email (if configured) based on the `email_send_on` setting
4. Display a summary in the console

**Email content:**

The email will contain:
- Overall status (success or warning message)
- List of only the metrics that have problems (failed verifications)
- For each failed metric: name, current value, description (if available), and which rule failed
- Metrics are grouped by their groups (if applicable)

**Scheduling the check:**

You can schedule the rake task to run automatically using cron or a job scheduler like [whenever](https://github.com/javan/whener):

```ruby
# config/schedule.rb (whenever gem)
every 1.hour do
  rake "maxpage:check"
end
```

Or with cron:

```bash
# Run every hour
0 * * * * cd /path/to/app && bundle exec rake maxpage:check RAILS_ENV=production
```

### Phone notifications (Web Push)

Besides email, __Max__ can push a notification to your phone when a metric fails. It uses the standard [Web Push](https://developer.mozilla.org/docs/Web/API/Push_API) protocol, so there is no app to install and no third-party service: people subscribe from a panel at `/status/notifications`.

1. Install the engine's migration and migrate:

```bash
$ bin/rails max_page:install:migrations
$ bin/rails db:migrate
```

2. Generate the VAPID keys (once) and put them in your initializer:

```bash
$ bundle exec rake maxpage:vapid_keys
```

```ruby
MaxPage.setup do
  vapid_public_key  '<PUBLIC-KEY>'      # or MAXPAGE_VAPID_PUBLIC_KEY
  vapid_private_key '<PRIVATE-KEY>'     # or MAXPAGE_VAPID_PRIVATE_KEY (keep it secret)
  vapid_subject     'mailto:you@example.com' # or MAXPAGE_VAPID_SUBJECT (defaults to email_to)
  push_send_on      :only_failures      # :always, :only_failures (default) or :never
end
```

3. Open `/status/notifications` on your phone and tap __Enable notifications__. Use __Send a test__ to check it works.

From now on `rake maxpage:check` pushes to every subscribed device (and removes devices that unsubscribed). Schedule it as described above.

Notes:
* The panel is protected by the same `before_action` block as the status page.
* __iPhone/iPad (iOS 16.4+):__ open the panel in Safari, choose _Share → Add to Home Screen_, and enable notifications from the installed app.
* Browsers require __HTTPS__ for push (except on `localhost`).
* Changing the VAPID keys invalidates every subscribed device.

### Pages for teams

When one status page is not for everybody, create a page per team. Each page shows only its metrics and has its own URL, history, JSON, push subscribers and email:

```ruby
MaxPage.setup do
  group 'Delayed Job' do ... end
  group 'Billing' do ... end
  metric 'Health check', verify: true do ... end   # not in any group

  page :infra, title: 'Infra', groups: ['Delayed Job'], metrics: ['Health check'],
               email_to: 'infra@example.com'

  page :money do
    title 'Money'
    groups 'Billing'
    email_to 'finance@example.com'
    before_action { head :forbidden unless current_user&.finance? }  # runs after the global before_action
    api_token ENV['MONEY_API_TOKEN']                                  # optional: replaces the global token for this page's JSON
  end
end
```

* `/status` keeps showing __everything__ (and links to the teams); a team is at `/status/pages/infra`, with `/status/pages/infra/notifications`, `/history` and `/metrics.json` under it.
* `groups` brings a whole group; `metrics` picks metrics by name (handy for the ones outside any group). A group or metric can be on more than one page.
* A phone subscribes to the page where it enables notifications and only hears about that page's metrics. The same phone can subscribe to several pages.
* With `email_to` a page gets its own email, with only its metrics (and its own `email_every` pace). The main page keeps using the global `email_to`.
* `before_action` of a page runs __after__ the global one, so the global login still applies.
* The history keeps one record per metric, so a metric on two pages has a single history.

## Examples

### Health status

Here we are checking the standard library `Net::HTTP` the request a URI:

```ruby
  metric 'Health check using Net::HTTP', verify: true do
    # Rescue errors returning false 
    result = Net::HTTP.get(URI('https://example.com/health/check')) rescue false

    # Double bang to return true because result is String if the request succeeded.
    !!result
  end
```

Now, some examples using [HTTParty](https://github.com/jnunemaker/httparty) to check the HTTP status.

```ruby
  require 'httparty'

  metric 'Health check', verify: true do
    HTTParty.get('https://example.com').success?
  end

  # Will warn once https://example.com/health/check will return the 404 status.
  metric 'Health check status code', verify: 200 do
    HTTParty.get('https://example.com/health/check').code
  end
```

### Database records

```ruby
  metric 'PostgreSQL records count', description: "Heroku's Hobby Dev plan limits to 10,000", verify: { max: 10_000 } do
    ActiveRecord::Base.connection.execute(%{
      select sum(c.reltuples) as rows
      from pg_class c
      join pg_namespace n on n.oid = c.relnamespace
      where c.relkind = 'r'
      and n.nspname not in ('information_schema','pg_catalog');
    }).first['rows']
  end
```

### Delayed::Job

```ruby
  group "Delayed Job" do
    metric 'Failures', verify: { max: 0 } do
      Delayed::Job.where.not(failed_at: nil).count
    end

    metric 'Size of the queue "mailer"' do
      Delayed::Job.where(queue: 'mailer').count
    end
  end
```

### Bugsnag errors

```ruby
  require 'httparty'

  metric 'Open errors on Bugsnag', verify: { max: 0 } do
    project_id = '<PROJECT-ID>'
    auth_token = '<AUTH-TOKEN>'
    response = HTTParty.get "https://api.bugsnag.com/projects/#{project_id}?auth_token=#{auth_token}"
    response['open_error_count']
  end
```

## Contributing

Contributions are welcome! Feel free to open an issue and pull request on [GitHub](https://github.com/lucasmncastro/maxpage).

## License
The gem is available as open source under the terms of the [MIT License](https://opensource.org/licenses/MIT).