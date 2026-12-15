$stdout.set_encoding('UTF-8') if $stdout.respond_to?(:set_encoding)

module UserValidationSystem
  module_function
  def create_min_length_validator(length)
    raise ArgumentError, 'Мінімальна довжина має бути додатним цілим числом.' unless length.is_a?(Integer) && length.positive?

    ->(value) do
      if !value.is_a?(String) || value.strip.length < length
        "Довжина повинна бути не менше #{length} символів"
      end
    end
  end

  def create_max_length_validator(length)
    raise ArgumentError, 'Максимальна довжина має бути додатним цілим числом.' unless length.is_a?(Integer) && length.positive?

    ->(value) do
      if !value.is_a?(String) || value.strip.length > length
        "Довжина повинна бути не більше #{length} символів"
      end
    end
  end

  def validate(value, rules)
    raise ArgumentError, 'Правила повинні бути передані у вигляді масиву.' unless rules.is_a?(Array)

    rules.each_with_object([]) do |rule, errors|
      raise ArgumentError, 'Кожне правило має підтримувати виклик (.call).' unless rule.respond_to?(:call)

      error_message = rule.call(value)
      errors << error_message if error_message.is_a?(String) && !error_message.empty?
    end
  end

  def validate_user(user, validators, conditional_rules = [])
    raise ArgumentError, 'Дані користувача мають бути Hash.' unless user.is_a?(Hash)
    raise ArgumentError, 'Словник валідаторів має бути Hash.' unless validators.is_a?(Hash)

    report = validators.each_with_object({}) do |(field, rules), result|
      result[field] = validate(user[field], rules)
    end

    conditional_rules.each do |cond_proc|
      raise ArgumentError, 'Умовне правило має бути обʼєктом Proc.' unless cond_proc.is_a?(Proc)

      cond_proc.call(user, report)
    end

    report
  end

  def process_users(users)
    raise ArgumentError, 'Очікується блок для обробки користувачів.' unless block_given?

    users.each do |user|
      yield(user)
    end
  end
end

include UserValidationSystem

IS_STRING = ->(val) { 'Значення повинно бути рядком' unless val.is_a?(String) }

VALID_AGE = ->(val) do
  unless val.is_a?(Integer) && val.between?(18, 100)
    'Вік повинен бути цілим числом від 18 до 100'
  end
end

VALID_EMAIL = ->(val) do
  unless val.is_a?(String) && val.match?(/\A[^@\s]+@[^@\s]+\.[^@\s]+\z/)
    'Некоректний email'
  end
end

PASSWORD_HAS_DIGIT = ->(val) do
  unless val.is_a?(String) && val.match?(/\d/)
    'Пароль повинен містити хоча б одну цифру'
  end
end

PASSWORD_HAS_UPPERCASE = ->(val) do
  unless val.is_a?(String) && val.match?(/[A-ZА-ЯІЇЄҐ]/)
    'Пароль повинен містити хоча б одну велику літеру'
  end
end

USER_VALIDATORS = {
  name: [
    IS_STRING,
    create_min_length_validator(3),
    create_max_length_validator(30)
  ].freeze,
  age: [
    VALID_AGE
  ].freeze,
  email: [
    VALID_EMAIL
  ].freeze,
  password: [
    IS_STRING,
    create_min_length_validator(8),
    PASSWORD_HAS_DIGIT,
    PASSWORD_HAS_UPPERCASE
  ].freeze
}.freeze

UNDER_21_PARENT_EMAIL_RULE = Proc.new do |user, report|
  age = user[:age]
  if age.is_a?(Integer) && age < 21
    report[:parent_email] ||= []
    parent_email = user[:parent_email]

    if parent_email.to_s.strip.empty?
      report[:parent_email] << "Для користувачів молодше 21 року поле parent_email є обов'язковим"
    else
      report[:parent_email].concat(validate(parent_email, [VALID_EMAIL]))
    end
  end
end

USERS = [
  {
    id: 1,
    name: 'Олена Коваленко',
    age: 24,
    email: 'olena.kovalenko@example.com',
    password: 'StrongPassword1'
  }.freeze,
  {
    id: 2,
    name: 'Ал',
    age: 16,
    email: 'invalid-email',
    password: 'weak'
  }.freeze,
  {
    id: 3,
    name: 'Максим Бондар',
    age: 19,
    email: 'maksym@example.com',
    password: 'Password2026',
    parent_email: ''
  }.freeze,
  {
    id: 4,
    name: 'Софія Ткаченко',
    age: 20,
    email: 'sofia@example.com',
    password: 'ValidPass9',
    parent_email: 'parent.tkachenko@example.com'
  }.freeze
].freeze

puts '=== ЗВІТ ПЕРЕВІРКИ ДАНИХ КОРИСТУВАЧІВ ==='

process_users(USERS) do |user|
  report = validate_user(user, USER_VALIDATORS, [UNDER_21_PARENT_EMAIL_RULE])
  has_errors = report.values.any? { |errs| !errs.empty? }

  puts "\nКористувач ##{user[:id]} (#{user[:name].inspect}, вік: #{user[:age]}):"
  puts "Статус: #{has_errors ? 'Є ПОМИЛКИ ВАЛІДАЦІЇ' : 'УСПІШНО ПРОЙДЕНО'}"

  report.each do |field, errors|
    if errors.empty?
      puts "  #{field}: [] (ОК)"
    else
      puts "  #{field}: #{errors.inspect}"
    end
  end
end