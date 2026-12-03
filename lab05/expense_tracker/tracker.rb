require 'json'
require 'date'
require 'set'
require_relative 'expense'
require_relative 'storage'
require_relative 'errors'

module ExpenseTracker
  class Tracker
    def initialize(storage)
      @storage = storage
      @expenses = @storage.load
    end

    def all_sorted
      @expenses.sort_by { |e| [e.date, e.id] }
    end

    def empty?
      @expenses.empty?
    end

    def find_by_id(id)
      @expenses.find { |e| e.id == id }
    end

    def add_expense(date:, amount_in_kopecks:, category:, description:)
      new_id = next_id
      expense = Expense.new(
        id: new_id,
        date: date,
        amount_in_kopecks: amount_in_kopecks,
        category: category,
        description: description
      )

      commit_change(@expenses + [expense])
      expense
    end

    def delete_expense(id)
      target = find_by_id(id)
      return nil unless target

      updated = @expenses.reject { |e| e.id == id }
      commit_change(updated)
      target
    end

    def import_from_json(import_path)
      raise ImportError, "Файл не знайдено: '#{import_path}'." unless File.exist?(import_path)
      raise ImportError, "Вказаний шлях є директорією, а не файлом." if File.directory?(import_path)

      raw = File.read(import_path, encoding: 'UTF-8')
      raise ImportError, 'Файл імпорту порожній.' if raw.strip.empty?

      data = JSON.parse(raw)
      raise ImportError, 'Корінь JSON-файла імпорту повинен бути масивом.' unless data.is_a?(Array)

      used_ids = Set.new(@expenses.map(&:id))
      imported_expenses = []

      data.each_with_index do |item, idx|
        raise ImportError, "Запис ##{idx + 1} має бути об'єктом (Hash)." unless item.is_a?(Hash)

        candidate_id = item['id']
        # Якщо id відсутній, некоректний або вже зайнятий — генеруємо новий унікальний id
        assigned_id = if candidate_id.is_a?(Integer) && candidate_id.positive? && !used_ids.include?(candidate_id)
                        candidate_id
                      else
                        generate_unique_id(used_ids)
                      end

        expense = Expense.new(
          id: assigned_id,
          date: item['date'],
          amount_in_kopecks: item['amount_in_kopecks'],
          category: item['category'],
          description: item['description']
        )

        used_ids.add(expense.id)
        imported_expenses << expense
      rescue ValidationError => e
        raise ImportError, "Помилка валідації у записі ##{idx + 1}: #{e.message}"
      end

      commit_change(@expenses + imported_expenses)
      imported_expenses.size
    rescue JSON::ParserError => e
      raise ImportError, "Помилка парсингу JSON: #{e.message}"
    rescue SystemCallError => e
      raise ImportError, "Помилка читання файла: #{e.message}"
    end

    def filter_by_category(category)
      cat = category.to_s.strip.downcase
      unless Expense::ALLOWED_CATEGORIES.include?(cat)
        raise ValidationError, "Невідома категорія '#{category}'. Доступні: #{Expense::ALLOWED_CATEGORIES.join(', ')}."
      end

      all_sorted.select { |e| e.category == cat }
    end

    def filter_by_period(start_date_str, end_date_str)
      start_date = parse_date_strict(start_date_str, 'початкова')
      end_date = parse_date_strict(end_date_str, 'кінцева')

      if start_date > end_date
        raise ValidationError, "Початкова дата (#{start_date}) не може бути пізнішою за кінцеву (#{end_date})."
      end

      all_sorted.select { |e| e.date >= start_date && e.date <= end_date }
    end

    def total_kopecks(list = @expenses)
      list.sum(&:amount_in_kopecks)
    end

    def sum_by_category
      result = Expense::ALLOWED_CATEGORIES.to_h { |cat| [cat, 0] }
      @expenses.each do |e|
        result[e.category] += e.amount_in_kopecks
      end
      result
    end

    def max_expenses
      return [] if @expenses.empty?

      max_val = @expenses.map(&:amount_in_kopecks).max
      all_sorted.select { |e| e.amount_in_kopecks == max_val }
    end

    private

    # Атомарне оновлення в пам'яті(якщо запис на диск впаде — попередній стан збережеться)
    def commit_change(new_expenses_list)
      previous_state = @expenses
      @expenses = new_expenses_list
      @storage.save(@expenses)
    rescue StorageSaveError
      @expenses = previous_state
      raise
    end

    def next_id
      (@expenses.map(&:id).max || 0) + 1
    end

    def generate_unique_id(used_ids)
      candidate = (used_ids.max || 0) + 1
      candidate += 1 while used_ids.include?(candidate)
      candidate
    end

    def parse_date_strict(str, label)
      raise ValidationError, "Неправильний формат (#{label} дата): '#{str}'. Очікується YYYY-MM-DD." unless str.match?(/\A\d{4}-\d{2}-\d{2}\z/)

      Date.iso8601(str)
    rescue Date::Error
      raise ValidationError, "Неіснуюча календарна дата (#{label}): '#{str}'."
    end
  end
end