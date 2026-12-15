$stdout.set_encoding('UTF-8') if $stdout.respond_to?(:set_encoding)

module OrderProcessingSystem
  ALLOWED_STATUSES = %i[paid pending cancelled].freeze
  ALLOWED_CATEGORIES = %i[books electronics clothing].freeze

  module_function

  # Валідація структури та значень замовлення
  def validate_order!(order)
    raise ArgumentError, 'Замовлення має бути Hash.' unless order.is_a?(Hash)
    raise ArgumentError, "Некоректний ID: #{order[:id].inspect}" unless order[:id].is_a?(Integer) && order[:id].positive?
    raise ArgumentError, 'Порожнє імʼя клієнта.' if order[:customer].to_s.strip.empty?
    raise ArgumentError, "Некоректна сума: #{order[:amount].inspect}" unless order[:amount].is_a?(Numeric) && order[:amount] >= 0
    raise ArgumentError, "Невідомий статус: #{order[:status].inspect}" unless ALLOWED_STATUSES.include?(order[:status])
    raise ArgumentError, "Невідома категорія: #{order[:category].inspect}" unless ALLOWED_CATEGORIES.include?(order[:category])
  end

  def filter_orders(orders)
    raise ArgumentError, 'Очікується блок з умовою фільтрації.' unless block_given?

    orders.select do |order|
      validate_order!(order)
      yield(order)
    end
  end

  def apply_discount(order, rule)
    validate_order!(order)
    raise ArgumentError, 'Правило знижки має бути обʼєктом Proc або Lambda.' unless rule.respond_to?(:call)

    discounted_amount = rule.call(order)
    raise ArgumentError, 'Знижка повернула некоректну суму.' unless discounted_amount.is_a?(Numeric) && discounted_amount >= 0

    order.dup.merge(amount: discounted_amount.round(2)).freeze
  end

  def apply_discount_to_all(orders, rule)
    orders.map { |order| apply_discount(order, rule) }
  end

  def process_orders(orders, operation)
    raise ArgumentError, 'Операція має бути обʼєктом Proc.' unless operation.is_a?(Proc)

    orders.map do |order|
      validate_order!(order)
      operation.call(order)
    end
  end

  def calculate_stats(orders)
    orders.each { |order| validate_order!(order) }

    total_count = orders.reduce(0) { |count, _| count + 1 }
    paid_orders = orders.select { |order| order[:status] == :paid }
    paid_count = paid_orders.reduce(0) { |count, _| count + 1 }

    paid_amounts = paid_orders.map { |order| order[:amount] }
    paid_total = paid_amounts.reduce(0.0) { |sum, amount| sum + amount }.round(2)
    paid_average = paid_count.positive? ? (paid_total / paid_count).round(2) : 0.0

    {
      total_count: total_count,
      paid_count: paid_count,
      paid_total: paid_total,
      paid_average: paid_average
    }
  end
end

ORDERS = [
  { id: 1, customer: 'Олена Коваленко', amount: 1500.0, status: :paid, category: :clothing }.freeze,
  { id: 2, customer: 'Андрій Мельник', amount: 450.0, status: :paid, category: :books }.freeze,
  { id: 3, customer: 'Марія Шевченко', amount: 3200.0, status: :pending, category: :electronics }.freeze,
  { id: 4, customer: 'Дмитро Бондаренко', amount: 850.0, status: :cancelled, category: :books }.freeze,
  { id: 5, customer: 'Софія Ткаченко', amount: 2100.0, status: :paid, category: :electronics }.freeze,
  { id: 6, customer: 'Іван Савченко', amount: 600.0, status: :paid, category: :clothing }.freeze
].freeze

DISCOUNT_OVER_1000 = ->(order) { order[:amount] > 1000 ? order[:amount] * 0.90 : order[:amount] }
DISCOUNT_BOOKS     = ->(order) { order[:category] == :books ? order[:amount] * 0.95 : order[:amount] }
DISCOUNT_ELECTRONICS = ->(order) { order[:category] == :electronics ? order[:amount] * 0.85 : order[:amount] }

FORMAT_DESCRIPTION = Proc.new do |order|
  format(
    'Замовлення #%<id>d | Клієнт: %<customer>-18s | Категорія: %<category>-11s | Статус: %<status>-9s | Сума: %<amount>.2f грн',
    order
  )
end

PRINT_ORDER = Proc.new do |order|
  puts FORMAT_DESCRIPTION.call(order)
end

include OrderProcessingSystem

puts '=== 1. ПОЧАТКОВІ ЗАМОВЛЕННЯ (Proc PRINT_ORDER) ==='
process_orders(ORDERS, PRINT_ORDER)

puts "\n=== 2. ФІЛЬТРАЦІЯ ЧЕРЕЗ BLOCK ==="
puts '-- Оплачені замовлення (status == :paid):'
paid_only = filter_orders(ORDERS) { |o| o[:status] == :paid }
process_orders(paid_only, PRINT_ORDER)

puts "\n-- Замовлення дорожчі за 1000 грн:"
expensive_only = filter_orders(ORDERS) { |o| o[:amount] > 1000 }
process_orders(expensive_only, PRINT_ORDER)

puts "\n=== 3. ЗАСТОСУВАННЯ ЗНИЖОК (Lambda) ==="
puts '-- Знижка 15% на electronics (для всіх замовлень, але діє лише на electronics):'
electronics_discounted = apply_discount_to_all(ORDERS, DISCOUNT_ELECTRONICS)
process_orders(electronics_discounted, PRINT_ORDER)

puts "\n-- Знижка 10% на замовлення понад 1000 грн (приклад для замовлення #1):"
single_discounted = apply_discount(ORDERS.first, DISCOUNT_OVER_1000)
puts "Оригінал : #{FORMAT_DESCRIPTION.call(ORDERS.first)}"
puts "Копія    : #{FORMAT_DESCRIPTION.call(single_discounted)}"

puts "\n-- Знижка 5% на books (приклад для замовлення #2):"
book_discounted = apply_discount(ORDERS[1], DISCOUNT_BOOKS)
puts "Оригінал : #{FORMAT_DESCRIPTION.call(ORDERS[1])}"
puts "Копія    : #{FORMAT_DESCRIPTION.call(book_discounted)}"

puts "\n=== 4. СТАТИСТИКА ЗА ПОЧАТКОВИМИ ДАНИМИ (select, map, reduce) ==="
stats = calculate_stats(ORDERS)
puts "Усього замовлень        : #{stats[:total_count]}"
puts "Оплачених замовлень     : #{stats[:paid_count]}"
puts "Загальна сума оплачених : #{format('%.2f грн', stats[:paid_total])}"
puts "Середня сума оплачених  : #{format('%.2f грн', stats[:paid_average])}"