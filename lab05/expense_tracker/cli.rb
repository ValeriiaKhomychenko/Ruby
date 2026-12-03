require_relative 'tracker'
require_relative 'expense'
require_relative 'errors'

module ExpenseTracker
  class CLI
    def initialize(tracker)
      @tracker = tracker
    end

    def run
      loop do
        print_main_menu
        choice = read_line('Оберіть дію (1-7): ')

        case choice
        when '1' then handle_add
        when '2' then handle_list_all
        when '3' then handle_filter_menu
        when '4' then handle_delete
        when '5' then handle_stats_menu
        when '6' then handle_import
        when '7'
          puts "\nРоботу завершено. До побачення!"
          break
        else
          puts "\n[Помилка] Невідома команда '#{choice}'. Введіть число від 1 до 7."
        end
      end
    end

    private

    def print_main_menu
      puts "\n" + '=' * 46
      puts '               EXPENSE TRACKER'
      puts '=' * 46
      puts '1. Додати витрату'
      puts '2. Переглянути всі витрати'
      puts '3. Фільтрація за категорією та періодом'
      puts '4. Видалити витрату за ID'
      puts '5. Переглянути статистику'
      puts '6. Імпортувати витрати з JSON-файла'
      puts '7. Завершити роботу'
      puts '=' * 46
    end

    def handle_add
      puts "\n--- Додавання нової витрати ---"
      date_str = read_line('Дата (YYYY-MM-DD): ')
      amount_str = read_line('Сума в копійках (ціле додатне число, напр. 12550): ')
      puts "Доступні категорії: #{Expense::ALLOWED_CATEGORIES.join(', ')}"
      category_str = read_line('Категорія: ')
      desc_str = read_line('Опис (до 200 символів): ')

      unless amount_str.match?(/\A\d+\z/)
        puts '[Помилка] Сума має бути цілим додатним числом копійок без літер чи знаків.'
        return
      end

      expense = @tracker.add_expense(
        date: date_str,
        amount_in_kopecks: amount_str.to_i,
        category: category_str,
        description: desc_str
      )
      puts "\n[Успіх] Витрату додано з ID=#{expense.id} (#{expense.formatted_amount})."
    rescue ValidationError, StorageSaveError => e
      puts "\n[Помилка] #{e.message}"
    end

    def handle_list_all
      puts "\n--- Усі витрати ---"
      expenses = @tracker.all_sorted
      if expenses.empty?
        puts 'Список витрат порожній.'
        return
      end

      print_table(expenses)
      puts "Загальна сума: #{format_kopecks(@tracker.total_kopecks(expenses))}"
    end

    def handle_filter_menu
      loop do
        puts "\n--- Фільтрація ---"
        puts '1. За категорією'
        puts '2. За періодом дат (включно)'
        puts '3. Повернутися до головного меню'
        choice = read_line('Оберіть варіант (1-3): ')

        case choice
        when '1'
          puts "Категорії: #{Expense::ALLOWED_CATEGORIES.join(', ')}"
          cat = read_line('Введіть категорію: ')
          begin
            filtered = @tracker.filter_by_category(cat)
            show_filtered_result(filtered, "категорією '#{cat.strip.downcase}'")
          rescue ValidationError => e
            puts "\n[Помилка] #{e.message}"
          end
        when '2'
          start_str = read_line('Початкова дата (YYYY-MM-DD): ')
          end_str = read_line('Кінцева дата (YYYY-MM-DD): ')
          begin
            filtered = @tracker.filter_by_period(start_str, end_str)
            show_filtered_result(filtered, "періодом #{start_str} .. #{end_str}")
          rescue ValidationError => e
            puts "\n[Помилка] #{e.message}"
          end
        when '3'
          break
        else
          puts "\n[Помилка] Неправильний вибір. Введіть 1, 2 або 3."
        end
      end
    end

    def show_filtered_result(list, label)
      if list.empty?
        puts "\nЗа #{label} витрат не знайдено. Сума: 0.00 грн."
      else
        puts "\nРезультати за #{label}:"
        print_table(list)
        puts "Сума за вибіркою: #{format_kopecks(@tracker.total_kopecks(list))}"
      end
    end

    def handle_delete
      puts "\n--- Видалення витрати ---"
      if @tracker.empty?
        puts 'Список витрат порожній, видаляти нічого.'
        return
      end

      id_str = read_line('Введіть ID витрати для видалення: ')
      unless id_str.match?(/\A\d+\z/) && id_str.to_i.positive?
        puts '[Помилка] ID має бути додатним цілим числом.'
        return
      end

      target = @tracker.find_by_id(id_str.to_i)
      unless target
        puts "[Помилка] Витрату з ID=#{id_str} не знайдено."
        return
      end

      puts "\nЗнайдено запис:"
      print_table([target])
      confirm = read_line('Ви впевнені, що хочете видалити цей запис? (y/n): ').downcase

      if %w[y yes так].include?(confirm)
        @tracker.delete_expense(target.id)
        puts "\n[Успіх] Витрату з ID=#{target.id} видалено."
      else
        puts "\nВидалення скасовано."
      end
    rescue StorageSaveError => e
      puts "\n[Помилка] #{e.message}"
    end

    def handle_stats_menu
      loop do
        puts "\n--- Статистика ---"
        puts '1. Загальна сума витрат'
        puts '2. Сума за кожною категорією'
        puts '3. Найбільша витрата (або кілька однакових)'
        puts '4. Сума за заданий період'
        puts '5. Повернутися до головного меню'
        choice = read_line('Оберіть варіант (1-5): ')

        case choice
        when '1'
          puts "\nЗагальна сума всіх витрат: #{format_kopecks(@tracker.total_kopecks)}"
        when '2'
          puts "\n--- Витрати за категоріями ---"
          @tracker.sum_by_category.each do |cat, kopecks|
            printf("%-15s : %s\n", cat, format_kopecks(kopecks))
          end
        when '3'
          max_list = @tracker.max_expenses
          if max_list.empty?
            puts "\nВитрат ще немає. Найбільша сума: 0.00 грн."
          else
            puts "\nНайбільша витрата (#{format_kopecks(max_list.first.amount_in_kopecks)}):"
            print_table(max_list)
          end
        when '4'
          start_str = read_line('Початкова дата (YYYY-MM-DD): ')
          end_str = read_line('Кінцева дата (YYYY-MM-DD): ')
          begin
            filtered = @tracker.filter_by_period(start_str, end_str)
            if filtered.empty?
              puts "\nЗа період #{start_str} .. #{end_str} витрат не знайдено. Сума: 0.00 грн."
            else
              puts "\nЗа період #{start_str} .. #{end_str} знайдено записів: #{filtered.size}."
              puts "Сума за період: #{format_kopecks(@tracker.total_kopecks(filtered))}"
            end
          rescue ValidationError => e
            puts "\n[Помилка] #{e.message}"
          end
        when '5'
          break
        else
          puts "\n[Помилка] Неправильний вибір. Введіть число від 1 до 5."
        end
      end
    end

    def handle_import
      puts "\n--- Імпорт витрат із JSON-файла ---"
      raw_path = read_line('Введіть шлях до JSON-файла (відносно папки проєкту або абсолютний): ')
      if raw_path.empty?
        puts '[Помилка] Шлях до файла не може бути порожнім.'
        return
      end

      resolved_path = File.absolute_path?(raw_path) ? raw_path : File.expand_path(raw_path, Dir.pwd)
      count = @tracker.import_from_json(resolved_path)
      puts "\n[Успіх] Імпортовано записів: #{count}."
    rescue ImportError, StorageSaveError => e
      puts "\n[Помилка] #{e.message}"
    end

    def print_table(expenses)
      header = format('%-5s | %-10s | %-13s | %-14s | %s', 'ID', 'Дата', 'Сума', 'Категорія', 'Опис')
      separator = '-' * header.length
      puts separator
      puts header
      puts separator
      expenses.each do |e|
        printf(
          "%-5d | %-10s | %13s | %-14s | %s\n",
          e.id,
          e.date.strftime('%Y-%m-%d'),
          e.formatted_amount,
          e.category,
          e.description
        )
      end
      puts separator
    end

    def format_kopecks(kopecks)
      format('%.2f грн', kopecks / 100.0)
    end

    def read_line(prompt)
      print prompt
      input = $stdin.gets
      if input.nil?
        puts "\nВвід завершено (EOF). Вихід із програми."
        exit(0)
      end
      input.encode('UTF-8', invalid: :replace, undef: :replace).strip
    end
  end
end