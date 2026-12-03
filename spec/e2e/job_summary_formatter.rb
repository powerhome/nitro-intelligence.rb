# The public summary contains only RSpec counts and spec locations.
class JobSummaryFormatter
  RSpec::Core::Formatters.register self, :dump_summary

  def initialize(output)
    @output = output
  end

  def dump_summary(summary)
    @output.puts summary.totals_line
    return if summary.failed_examples.empty?

    @output.puts ""
    summary.failed_examples.each { |example| @output.puts "    #{example.location}" }
  end
end
