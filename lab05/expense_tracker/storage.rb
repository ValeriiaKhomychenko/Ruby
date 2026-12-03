require 'json'
require 'fileutils'
require 'set'
require_relative 'expense'
require_relative 'errors'

module ExpenseTracker
  class Storage
    def initialize(file_path)
      @file_path = file_path
    end

    def load
      return [] unless File.exist?(@file_path)

      raw = File.read(@file_path, encoding: 'UTF-8')
      raise StorageCorruptedError, 'Файл даних порожній.' if raw.strip.empty?

      data = JSON.parse(raw)
      raise StorageCorruptedError, 'Корінь JSON-файла має бути масивом.' unless data.is_a?(Array)

      seen_ids = Set.new
      data.map.with_index(1) do |item, index|
        expense = Expense.from_hash(item)
        if seen_ids.include?(expense.id)
          raise StorageCorruptedError, "Виявлено дублікат id=#{expense.id} у записі ##{index}."
        end

        seen_ids.add(expense.id)
        expense
      end
    rescue JSON::ParserError => e
      raise StorageCorruptedError, "Пошкоджений формат JSON: #{e.message}"
    rescue ValidationError => e
      raise StorageCorruptedError, "Некоректний запис у файлі даних: #{e.message}"
    rescue SystemCallError => e
      raise StorageCorruptedError, "Помилка читання файла даних: #{e.message}"
    end

    def save(expenses)
      dir = File.dirname(@file_path)
      FileUtils.mkdir_p(dir)
      tmp_path = "#{@file_path}.tmp.#{Process.pid}"

      json_content = JSON.pretty_generate(expenses.map(&:to_h))
      File.write(tmp_path, json_content, encoding: 'UTF-8')
      File.rename(tmp_path, @file_path)
    rescue StandardError => e
      File.delete(tmp_path) if tmp_path && File.exist?(tmp_path)
      raise StorageSaveError, "Не вдалося зберегти дані на диск: #{e.message}"
    end
  end
end