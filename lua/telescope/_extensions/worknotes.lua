return require("telescope").register_extension({
  exports = {
    notes = require("worknotes.telescope").notes,
    meetings = require("worknotes.telescope").meetings,
    tasks = require("worknotes.telescope").tasks,
  },
})
