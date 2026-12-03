module ExpenseTracker
  class Error < StandardError; end
  class ValidationError < Error; end
  class StorageCorruptedError < Error; end
  class StorageSaveError < Error; end
  class ImportError < Error; end
end

