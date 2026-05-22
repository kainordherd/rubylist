class Rack::Attack
  Rack::Attack.cache.store = if ENV["REDIS_URL"].present?
    ActiveSupport::Cache::RedisCacheStore.new(url: ENV["REDIS_URL"], namespace: "rubylist-rate-limit")
  else
    ActiveSupport::Cache::MemoryStore.new
  end

  throttle("login/ip", limit: 12, period: 5.minutes) do |req|
    req.ip if req.path.start_with?("/login") && req.post?
  end

  throttle("login/email", limit: 6, period: 10.minutes) do |req|
    req.params["email"].to_s.downcase.presence if req.path == "/login" && req.post?
  end

  throttle("postmark-webhooks/ip", limit: 120, period: 1.minute) do |req|
    req.ip if req.path.start_with?("/webhooks/postmark/")
  end

  self.throttled_responder = lambda do |_request|
    [ 429, { "Content-Type" => "text/plain" }, [ "rate limit exceeded\n" ] ]
  end
end

Rails.application.config.middleware.use Rack::Attack
