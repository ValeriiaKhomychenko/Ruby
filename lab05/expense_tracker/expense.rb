require 'date'
require_relative 'errors'

module ExpenseTracker
  class Expense
    ALLOWED_CATEGORIES = %w[food transport study entertainment other].freeze
    MAX_DESC_LENGTH = 200

    attr_reader :id, :date, :amount_in_kopecks, :category, :description

    def initialize(id:, date:, amount_in_kopecks:, category:, description:)
      @id = validate_id(id)
      @date = validate_date(date)
      @amount_in_kopecks = validate_amount(amount_in_kopecks)
      @category = validate_category(category)
      @description = validate_description(description)
    end

    def self.from_hash(hash)
      raise ValidationError, 'Запис повинен бути JSON-обʼєктом (Hash).' unless hash.is_a?(Hash)

      new(
        id: hash['id'],
        date: hash['date'],
        amount_in_kopecks: hash['amount_in_kopecks'],
        category: hash['category'],
        description: hash['description']
      )
    end

    def to_h
      {
        'id' => @id,
        'date' => @date.strftime('%Y-%m-%d'),
        'amount_in_kopecks' => @amount_in_kopecks,
        'category' => @category,
        'description' => @description
      }
    end

    def formatted_amount
      format('%.2f грн', @amount_in_kopecks / 100.0)
    end

    private

    def validate_id(value)
      unless value.is_a?(Integer) && value.positive?
        raise ValidationError, "Некоректний id (#{value.inspect}): має бути додатним цілим числом."
      end

      value
    end

    def validate_date(value)
      raise ValidationError, 'Дата має бути рядком у форматі YYYY-MM-DD.' unless value.is_a?(String)
      raise ValidationError, "Неправильний формат дати '#{value}' (очікується YYYY-MM-DD)." unless value.match?(/\A\d{4}-\d{2}-\d{2}\z/)

      Date.iso8601(value)
    rescue Date::Error
      raise ValidationError, "Неіснуюча календарна дата: '#{value}'."
    end

    def validate_amount(value)
      unless value.is_a?(Integer) && value.positive?
        raise ValidationError, "Сума (#{value.inspect}) має бути додатним цілим числом копійок."
      end

      value
    end

    def validate_category(value)
      cat = value.to_s.strip.downcase
      unless ALLOWED_CATEGORIES.include?(cat)
        raise ValidationError, "Невідома категорія '#{value}'. Дозволені: #{ALLOWED_CATEGORIES.join(', ')}."
      end

      cat
    end

    def validate_description(value)
      raise ValidationError, 'Опис має бути рядком.' unless value.is_a?(String)

      cleaned = value.strip
      raise ValidationError, 'Опис не може бути порожнім.' if cleaned.empty?
      raise ValidationError, "Опис занадто довгий (#{cleaned.length} > #{MAX_DESC_LENGTH} символів)." if cleaned.length > MAX_DESC_LENGTH

      cleaned
    end
  end
end