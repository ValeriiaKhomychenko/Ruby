$stdout.set_encoding('UTF-8') if $stdout.respond_to?(:set_encoding)

class EventBus
  def initialize
    @subscribers = Hash.new { |hash, key| hash[key] = [] }
    @filters = Hash.new { |hash, key| hash[key] = [] }
    @middlewares = []
    @error_handlers = []
    @next_id = 0
    @history = []
  end

  def subscribe(event, &block)
    event_key = normalize_event(event)
    raise ArgumentError, 'Для subscribe потрібен блок обробника.' unless block_given?

    id = next_subscriber_id
    @subscribers[event_key] << { id: id, handler: block }
    id
  end

  def unsubscribe(event, id)
    event_key = normalize_event(event)
    list = @subscribers[event_key]
    initial_size = list.size

    list.reject! { |sub| sub[:id] == id }
    list.size < initial_size
  end

  def use(middleware)
    raise ArgumentError, 'Middleware має бути обʼєктом Proc або Lambda.' unless middleware.is_a?(Proc)

    @middlewares << middleware
    self
  end

  def add_filter(event, predicate)
    event_key = normalize_event(event)
    raise ArgumentError, 'Фільтр має бути обʼєктом Lambda.' unless predicate.is_a?(Proc) && predicate.lambda?

    @filters[event_key] << predicate
    self
  end

  def on_error(&block)
    raise ArgumentError, 'Для on_error потрібен блок.' unless block_given?

    @error_handlers << block
    self
  end

  def create_rate_limiter(limit)
    raise ArgumentError, 'Ліміт має бути додатним цілим числом.' unless limit.is_a?(Integer) && limit.positive?

    count = 0
    ->(_payload = nil) do
      if count < limit
        count += 1
        true
      else
        false
      end
    end
  end

  def publish(event, payload = nil)
    event_key = normalize_event(event)
    record = { event: event_key, rejected: false, success_calls: 0, error_calls: 0 }

    unless pass_filters?(event_key, payload)
      record[:rejected] = true
      @history << record
      return false
    end

    middleware_passed = false
    final_handler = ->(processed_payload) do
      middleware_passed = true
      dispatch_to_subscribers(event_key, processed_payload, record)
    end

    chain = build_middleware_chain(final_handler)
    chain.call(payload)

    record[:rejected] = true unless middleware_passed
    @history << record
    middleware_passed
  end

  def stats
    {
      published_events: @history.count,
      successful_calls: @history.sum { |r| r[:success_calls] },
      errors: @history.sum { |r| r[:error_calls] },
      rejected_events: @history.count { |r| r[:rejected] }
    }
  end

  private

  def normalize_event(event)
    key = event.to_s.strip
    raise ArgumentError, 'Назва події не може бути порожньою.' if key.empty?

    key.to_sym
  end

  def next_subscriber_id
    @next_id += 1
  end

  def pass_filters?(event_key, payload)
    @filters[event_key].all? { |predicate| predicate.call(payload) }
  end

  def build_middleware_chain(final_handler)
    @middlewares.reverse_each.reduce(final_handler) do |next_handler, middleware|
      ->(current_payload) { middleware.call(current_payload, next_handler) }
    end
  end

  def dispatch_to_subscribers(event_key, payload, record)
    @subscribers[event_key].dup.each do |sub|
      sub[:handler].call(payload)
      record[:success_calls] += 1
    rescue StandardError => e
      record[:error_calls] += 1
      notify_error_handlers(event_key, e, sub[:id])
    end
  end

  def notify_error_handlers(event_key, error, subscriber_id)
    if @error_handlers.empty?
      warn "[EventBus] Необроблена помилка у підписника ##{subscriber_id} для '#{event_key}': #{error.message}"
      return
    end

    @error_handlers.each do |handler|
      handler.call(event_key, error, subscriber_id)
    end
  end
end

bus = EventBus.new

bus.on_error do |event, error, subscriber_id|
  puts "  [ERROR HANDLER] Подія: #{event} | Підписник ##{subscriber_id} | Помилка: #{error.class} - #{error.message}"
end

logger_middleware = Proc.new do |payload, next_handler|
  puts "  [MW 1: Logger] Отримано дані: #{payload.inspect}"
  next_handler.call(payload)
end

enrich_middleware = ->(payload, next_handler) do
  if payload.is_a?(Hash) && payload[:blocked]
    puts '  [MW 2: Security] Подію заблоковано middleware (next_handler не викликано)!'
  else
    enriched = payload.is_a?(Hash) ? payload.merge(processed_at: '2026-12-15') : payload
    puts "  [MW 2: Enrich] Дані збагачено: #{enriched.inspect}"
    next_handler.call(enriched)
  end
end

bus.use(logger_middleware)
   .use(enrich_middleware)

rate_limiter = bus.create_rate_limiter(3)
positive_amount_filter = ->(payload) { payload.is_a?(Hash) && payload[:amount].to_i > 0 }

bus.add_filter(:order_created, rate_limiter)
bus.add_filter(:order_created, positive_amount_filter)

sub1 = bus.subscribe(:order_created) do |data|
  puts "  [Підписник ##{sub1}] Збереження замовлення ##{data[:id]} у БД (сума: #{data[:amount]} грн)"
end

sub2 = bus.subscribe(:order_created) do |data|
  raise 'Збій підключення до SMTP-сервера!' if data[:simulate_error]

  puts "  [Підписник ##{sub2}] Надіслано чек клієнту за замовленням ##{data[:id]}"
end

sub3 = bus.subscribe(:order_created) do |data|
  puts "  [Підписник ##{sub3}] Оновлено аналітику продажів (дата: #{data[:processed_at]})"
end

puts '=== ПУБЛІКАЦІЯ 1: Успішне замовлення (пройдуть усі 3 підписники) ==='
bus.publish(:order_created, { id: 101, amount: 500 })

puts "\n=== ПУБЛІКАЦІЯ 2: Помилка у Підписника #2 (Підписник #3 все одно спрацює) ==="
bus.publish(:order_created, { id: 102, amount: 1200, simulate_error: true })

puts "\n=== ПУБЛІКАЦІЯ 3: Відхилення фільтром суми (amount <= 0) ==="
bus.publish(:order_created, { id: 103, amount: -50 })

puts "\n=== ПУБЛІКАЦІЯ 4: Відписка Підписника #3 + блокування через Middleware ==="
bus.unsubscribe(:order_created, sub3)
puts "Підписника ##{sub3} видалено."
bus.publish(:order_created, { id: 104, amount: 300, blocked: true })

puts "\n=== ПУБЛІКАЦІЯ 5: Перевищення Rate Limiter (ліміт 3 вичерпано) ==="
bus.publish(:order_created, { id: 105, amount: 700 })

puts "\n=== ПІДСУМКОВА СТАТИСТИКА (Enumerable) ==="
stats = bus.stats
puts "Опубліковано подій          : #{stats[:published_events]}"
puts "Успішних викликів обробників: #{stats[:successful_calls]}"
puts "Помилок обробників          : #{stats[:errors]}"
puts "Відхилених подій            : #{stats[:rejected_events]}"