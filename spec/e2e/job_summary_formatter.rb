# Writes a GitHub Actions job summary alongside the usual RSpec log.
class JobSummaryFormatter
  RSpec::Core::Formatters.register self, :dump_summary

  def initialize(output)
    @output = output
  end

  def dump_summary(summary)
    @output.puts summary.totals_line
    summary.failed_examples.each do |example|
      @output.puts "", "    #{example.full_description}", "    #{example.location}"
      # Some errors contain an entire gateway response. Keep the full error in the job log.
      error = example.exception
      "#{error.class}: #{error.message}"[0, 2000].each_line { |line| @output.puts "    #{line}" }
    end
  end
end
