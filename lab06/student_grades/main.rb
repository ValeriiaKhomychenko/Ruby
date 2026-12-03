require 'csv'

$stdin.set_encoding('UTF-8') if $stdin.respond_to?(:set_encoding)
$stdout.set_encoding('UTF-8') if $stdout.respond_to?(:set_encoding)

class StudentPerformanceApp
  DATA_FILE = File.join(__dir__, 'grades.csv')
  REPORT_FILE = File.join(__dir__, 'report.txt')
  HEADERS = %w[name subject grade].freeze

  def initialize
    @records = []
  end

  def run
    return unless load_data

    loop do
      print_menu
      choice = read_input('Оберіть дію (1-11): ')

      case choice
      when '1'  then show_all_records
      when '2'  then show_student_averages
      when '3'  then show_top_and_bottom_students
      when '4'  then show_subject_averages
      when '5'  then search_student
      when '6'  then add_record
      when '7'  then edit_record
      when '8'  then delete_record
      when '9'  then generate_report
      when '10' then reload_data
      when '11'
        puts "\nРоботу завершено. До побачення!"
        break
      else
        puts "\n[Помилка] Невідома команда '#{choice}'. Введіть число від 1 до 11."
      end
    end
  end

  private

  #Робота з CSV та валідація

  def load_data
    unless File.exist?(DATA_FILE)
      puts "[Критична помилка] Файл '#{DATA_FILE}' не знайдено."
      return false
    end

    if File.zero?(DATA_FILE)
      puts "[Критична помилка] Файл '#{DATA_FILE}' порожній."
      return false
    end

    loaded = []
    CSV.foreach(DATA_FILE, headers: true, encoding: 'UTF-8').with_index(2) do |row, line_num|
      raise ArgumentError, "Неправильні заголовки CSV (очікуються: #{HEADERS.join(', ')})" unless row.headers == HEADERS

      name = row['name'].to_s.strip
      subject = row['subject'].to_s.strip
      grade_str = row['grade'].to_s.strip

      validate_record!(name, subject, grade_str, line_num)
      loaded << { name: name, subject: subject, grade: grade_str.to_i }
    end

    if loaded.empty?
      puts "[Попередження] У файлі '#{DATA_FILE}' є лише заголовки без жодного запису."
    end

    @records = loaded
    puts "[Успіх] Завантажено записів: #{@records.size}."
    true
  rescue CSV::MalformedCSVError => e
    puts "[Помилка формату CSV] Пошкоджений файл: #{e.message}"
    false
  rescue ArgumentError => e
    puts "[Помилка валідації даних] #{e.message}"
    false
  rescue StandardError => e
    puts "[Непередбачена помилка читання] #{e.message}"
    false
  end

  def save_data
    CSV.open(DATA_FILE, 'w', encoding: 'UTF-8') do |csv|
      csv << HEADERS
      @records.each do |rec|
        csv << [rec[:name], rec[:subject], rec[:grade]]
      end
    end
    true
  rescue StandardError => e
    puts "[Помилка збереження у файл] Не вдалося оновити '#{DATA_FILE}': #{e.message}"
    false
  end

  def validate_record!(name, subject, grade_str, line_num = nil)
    prefix = line_num ? "Рядок #{line_num}: " : ''

    raise ArgumentError, "#{prefix}Ім'я студента не може бути порожнім." if name.empty?
    raise ArgumentError, "#{prefix}Назва предмета не може бути порожньою." if subject.empty?
    raise ArgumentError, "#{prefix}Оцінка '#{grade_str}' має бути цілим числом." unless grade_str.match?(/\A\d+\z/)

    grade = grade_str.to_i
    raise ArgumentError, "#{prefix}Оцінка (#{grade}) має бути в межах від 0 до 100." unless grade.between?(0, 100)
  end

  def reload_data
    puts "\n--- Перезавантаження даних із CSV ---"
    load_data
  end

  #Розрахунки та статистика

  def student_averages
    return {} if @records.empty?

    @records.group_by { |r| r[:name] }.transform_values do |recs|
      (recs.sum { |r| r[:grade] }.to_f / recs.size).round(2)
    end
  end

  def subject_averages
    return {} if @records.empty?

    @records.group_by { |r| r[:subject] }.transform_values do |recs|
      (recs.sum { |r| r[:grade] }.to_f / recs.size).round(2)
    end
  end

  def top_and_bottom_students
    avgs = student_averages
    return nil if avgs.empty?

    max_avg = avgs.values.max
    min_avg = avgs.values.min

    {
      max_score: max_avg,
      top_students: avgs.select { |_, avg| avg == max_avg }.keys,
      min_score: min_avg,
      bottom_students: avgs.select { |_, avg| avg == min_avg }.keys
    }
  end

  #Пункти меню (перегляд та аналітика)

  def print_menu
    puts "\n" + '=' * 50
    puts '         АНАЛІЗ УСПІШНОСТІ СТУДЕНТІВ'
    puts '=' * 50
    puts '1. Вивести список усіх студентів та їхніх оцінок'
    puts '2. Розрахувати середній бал кожного студента'
    puts '3. Визначити студентів із найвищим і найнижчим балом'
    puts '4. Розрахувати середній бал за кожним предметом'
    puts '5. Пошук студента за іменем'
    puts '6. Додати нову оцінку'
    puts '7. Редагувати існуючу оцінку'
    puts '8. Видалити оцінку'
    puts '9. Сформувати та зберегти звіт у report.txt'
    puts '10. Перечитати дані з grades.csv'
    puts '11. Вихід'
    puts '=' * 50
  end

  def show_all_records
    puts "\n--- Усі записи (#{@records.size}) ---"
    if @records.empty?
      puts 'Список порожній.'
      return
    end

    print_records_table(@records)
  end

  def show_student_averages
    puts "\n--- Середній бал кожного студента ---"
    avgs = student_averages
    if avgs.empty?
      puts 'Немає даних для розрахунку.'
      return
    end

    avgs.sort_by { |name, _| name }.each do |name, avg|
      printf("%-20s : %.2f\n", name, avg)
    end
  end

  def show_top_and_bottom_students
    puts "\n--- Лідери та аутсайдери за середнім балом ---"
    stats = top_and_bottom_students
    if stats.nil?
      puts 'Немає даних для аналізу.'
      return
    end

    puts "Найвищий середній бал (#{format('%.2f', stats[:max_score])}): #{stats[:top_students].join(', ')}"
    puts "Найнижчий середній бал (#{format('%.2f', stats[:min_score])}): #{stats[:bottom_students].join(', ')}"
  end

  def show_subject_averages
    puts "\n--- Середній бал за предметами ---"
    avgs = subject_averages
    if avgs.empty?
      puts 'Немає даних для розрахунку.'
      return
    end

    avgs.sort_by { |subj, _| subj }.each do |subj, avg|
      printf("%-20s : %.2f\n", subj, avg)
    end
  end

  def search_student
    puts "\n--- Пошук студента ---"
    query = read_input("Введіть ім'я студента (або частину імені): ")
    if query.empty?
      puts '[Помилка] Пошуковий запит не може бути порожнім.'
      return
    end

    found = @records.select { |r| r[:name].downcase.include?(query.downcase) }
    if found.empty?
      puts "Записів для студента '#{query}' не знайдено."
      return
    end

    print_records_table(found)

    # Групуємо знайдених за точним іменем, щоб показати середній бал кожного знайденого студента
    found.group_by { |r| r[:name] }.each do |name, recs|
      avg = (recs.sum { |r| r[:grade] }.to_f / recs.size).round(2)
      puts "Середній бал (#{name}): #{format('%.2f', avg)}"
    end
  end

  # CRUD: додавання, редагування, видалення

  def add_record
    puts "\n--- Додавання оцінки ---"
    name = read_input("Ім'я студента: ")
    subject = read_input('Предмет: ')
    grade_str = read_input('Оцінка (0-100): ')

    validate_record!(name, subject, grade_str)
    new_record = { name: name, subject: subject, grade: grade_str.to_i }

    @records << new_record
    if save_data
      puts "[Успіх] Запис (#{name} — #{subject}: #{grade_str}) додано та збережено у CSV."
    else
      @records.pop
    end
  rescue ArgumentError => e
    puts "[Помилка] #{e.message}"
  end

  def edit_record
    puts "\n--- Редагування оцінки ---"
    if @records.empty?
      puts 'Список порожній, редагувати нічого.'
      return
    end

    print_records_table(@records)
    idx_str = read_input("Введіть номер запису (№) для редагування (1-#{@records.size}): ")
    idx = parse_index(idx_str)
    return if idx.nil?

    record = @records[idx]
    puts "Обрано: #{record[:name]} | #{record[:subject]} | #{record[:grade]}"
    puts '(Натисніть Enter, щоб залишити поточне значення без змін)'

    new_name = read_input("Нове ім'я [#{record[:name]}]: ")
    new_subject = read_input("Новий предмет [#{record[:subject]}]: ")
    new_grade_str = read_input("Нова оцінка [#{record[:grade]}]: ")

    final_name = new_name.empty? ? record[:name] : new_name
    final_subject = new_subject.empty? ? record[:subject] : new_subject
    final_grade_str = new_grade_str.empty? ? record[:grade].to_s : new_grade_str

    validate_record!(final_name, final_subject, final_grade_str)

    old_record = record.dup
    @records[idx] = { name: final_name, subject: final_subject, grade: final_grade_str.to_i }

    if save_data
      puts '[Успіх] Запис оновлено та збережено у CSV.'
    else
      @records[idx] = old_record
    end
  rescue ArgumentError => e
    puts "[Помилка] #{e.message}"
  end

  def delete_record
    puts "\n--- Видалення оцінки ---"
    if @records.empty?
      puts 'Список порожній, видаляти нічого.'
      return
    end

    print_records_table(@records)
    idx_str = read_input("Введіть номер запису (№) для видалення (1-#{@records.size}): ")
    idx = parse_index(idx_str)
    return if idx.nil?

    target = @records[idx]
    confirm = read_input("Видалити запис '#{target[:name]} - #{target[:subject]} (#{target[:grade]})'? (y/n): ").downcase

    unless %w[y yes так].include?(confirm)
      puts 'Видалення скасовано.'
      return
    end

    removed = @records.delete_at(idx)
    if save_data
      puts '[Успіх] Запис видалено, файл CSV оновлено.'
    else
      @records.insert(idx, removed)
    end
  end

  #Генерація звіту

  def generate_report
    puts "\n--- Формування статистичного звіту ---"
    if @records.empty?
      puts '[Попередження] Немає даних для формування звіту.'
      return
    end

    lines = []
    lines << '=' * 55
    lines << '         СТАТИСТИЧНИЙ ЗВІТ УСПІШНОСТІ СТУДЕНТІВ'
    lines << "         Дата формування: #{Time.now.strftime('%Y-%m-%d %H:%M:%S')}"
    lines << '=' * 55
    lines << ''
    lines << "1. ЗАГАЛЬНА КІЛЬКІСТЬ ЗАПИСІВ: #{@records.size}"
    lines << ''
    lines << '2. УСІ ОЦІНКИ СТУДЕНТІВ:'
    @records.each_with_index do |r, i|
      lines << format('   %2d. %-15s | %-15s | %3d', i + 1, r[:name], r[:subject], r[:grade])
    end

    lines << ''
    lines << '3. СЕРЕДНІЙ БАЛ КОЖНОГО СТУДЕНТА:'
    student_averages.sort_by { |name, _| name }.each do |name, avg|
      lines << format('   %-20s : %.2f', name, avg)
    end

    stats = top_and_bottom_students
    lines << ''
    lines << '4. НАЙВИЩИЙ ТА НАЙНИЖЧИЙ СЕРЕДНІЙ БАЛ:'
    lines << "   Найвищий бал (#{format('%.2f', stats[:max_score])}): #{stats[:top_students].join(', ')}"
    lines << "   Найнижчий бал (#{format('%.2f', stats[:min_score])}): #{stats[:bottom_students].join(', ')}"

    lines << ''
    lines << '5. СЕРЕДНІЙ БАЛ ЗА ПРЕДМЕТАМИ:'
    subject_averages.sort_by { |subj, _| subj }.each do |subj, avg|
      lines << format('   %-20s : %.2f', subj, avg)
    end
    lines << '=' * 55

    File.write(REPORT_FILE, lines.join("\n") + "\n", encoding: 'UTF-8')
    puts "[Успіх] Звіт успішно збережено у файл: #{REPORT_FILE}"
  rescue StandardError => e
    puts "[Помилка запису звіту] Не вдалося створити report.txt: #{e.message}"
  end

  # Допоміжні методи виводу та вводу

  def print_records_table(list)
    header = format('%-4s | %-18s | %-18s | %s', '№', 'Студент', 'Предмет', 'Оцінка')
    sep = '-' * header.length
    puts sep
    puts header
    puts sep
    list.each_with_index do |r, idx|
      printf("%-4d | %-18s | %-18s | %d\n", idx + 1, r[:name], r[:subject], r[:grade])
    end
    puts sep
  end

  def parse_index(str)
    unless str.match?(/\A\d+\z/)
      puts '[Помилка] Номер запису має бути цілим додатним числом.'
      return nil
    end

    num = str.to_i
    unless num.between?(1, @records.size)
      puts "[Помилка] Номер має бути в межах від 1 до #{@records.size}."
      return nil
    end

    num - 1
  end

  def read_input(prompt)
    print prompt
    input = $stdin.gets
    if input.nil?
      puts "\nВвід завершено. Вихід."
      exit(0)
    end
    input.encode('UTF-8', invalid: :replace, undef: :replace).strip
  end
end

app = StudentPerformanceApp.new
app.run