# Oblyk API | Climbing Community API   

Oblyk is an open-source community website dedicated to climbing. It aims to build a large open-data database of cliffs, routes and climbing gyms in France and around the world that can be freely consulted via an API. Climbers can also use this tool to rate their crosses or find climbing partners.

This repository is the API part of the Oblyk project.  
For the front app, go here: [oblyk-app](https://github.com/oblyk/oblyk-app) 

## Dependencies

- ruby 3.4.13 ([Use Rbenv to manage Ruby versions](https://github.com/rbenv/rbenv))
- bundle >= 2.0.0
- docker >= 20.10
    - docker-compose >= 1.2
- vips >= 8.13

## Installation
```shell
# Clone project
git clone git@github.com:oblyk/oblyk-api.git

# Go to project folder
cd oblyk-api

# Install gem
bundle

# Copy example local_env.yml 
cp config/local_env.example.yml config/local_env.yml

# Up docker
docker compose up -d

# Create oblyk_development database
bundle exec rails db:setup
```

## Launch Oblyk rails server
```shell
bundle exec rails s
```
Go to [localhost:3000](http://localhost:3000)  
Enjoy!


## Create your organization for set yours API private key
First open rails console
```shell
bundle exec rails c
```
End create your organization
```ruby
my_organization = Organization.new name: 'My Awesome Organization', email: 'my@email.com', api_usage_type: 'personal'
my_organization.save
my_organization.api_access_token
# => vvPpFZhg...
# You can use this token in HttpApiAccessToken header
```

## Run sidekiq
Sidekiq si job system, start it to unstack the background tasks
```shell
bundle exec sidekiq
```
Go to [localhost:3000](http://localhost:3000/sidekiq) to see the monitor.  
Sidekiq user and password is configured in `config/local_env.yml`

## Helpers

### (re)Create MeiliSearch index
In a Rails console `rails c`
```ruby
[GuideBookPaper, Area, Gym, Word, User].each do |klass|
  klass.ms_reindex!
end
Crag.includes(:areas).ms_reindex!
CragRoute.joins(:crag, :crag_sector).includes(:crag, :crag_sector).ms_reindex!
Town.includes(:department).ms_reindex!
```

## Credits

- Color emoji on the gym labels (PDF): [Twemoji](https://github.com/jdecked/twemoji) graphics, copyright Twitter, Inc and other contributors, licensed under [CC-BY 4.0](https://creativecommons.org/licenses/by/4.0/), provided by the [prawn-emoji](https://github.com/hidakatsuya/prawn-emoji) gem.
- Place search: © [OpenStreetMap](https://www.openstreetmap.org/copyright) contributors, data available under the ODbL.
- Gym label fonts: [Google Fonts](https://fonts.google.com), under the SIL Open Font License (see `vendor/fonts/gym_labels/*/OFL.txt`).
- Route disc charts: inspired by [climbing_route_chart](https://github.com/hleroy/climbing_route_chart).
- Bike access to crags: [VéloGrimpe](https://velogrimpe.fr).
