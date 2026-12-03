require_relative 'storage'
require_relative 'tracker'
require_relative 'cli'
require_relative 'errors'

$stdin.set_encoding('UTF-8') if $stdin.respond_to?(:set_encoding)
$stdout.set_encoding('UTF-8') if $stdout.respond_to?(:set_encoding)

DATA_FILE = File.join(__dir__, 'data', 'expenses.json')

begin
  storage = ExpenseTracker::Storage.new(DATA_FILE)
  tracker = ExpenseTracker::Tracker.new(storage)
  cli = ExpenseTracker::CLI.new(tracker)
  cli.run
rescue ExpenseTracker::StorageCorruptedError => e
  warn "КРИТИЧНА ПОМИЛКА ЗАВАНТАЖЕННЯ ДАНИХ: #{e.message}"
  warn "Файл '#{DATA_FILE}' не було змінено. Виправте його або видаліть перед повторним запуском."
  exit(1)
end