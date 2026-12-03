require "stringio"
require_relative "e2e/job_summary_formatter"

RSpec.describe JobSummaryFormatter do
  it "publishes only the counts and source locations when an example fails" do
    failure = instance_double(RSpec::Core::Example, location: "./spec/e2e/image_spec.rb:89",
                                                    full_description: "example with runtime data",
                                                    exception: RuntimeError.new("private provider response"))
    summary = instance_double(RSpec::Core::Notifications::SummaryNotification,
                              totals_line: "3 examples, 1 failure", failed_examples: [failure])
    output = StringIO.new

    described_class.new(output).dump_summary(summary)

    expect(output.string).to eq("3 examples, 1 failure\n\n    ./spec/e2e/image_spec.rb:89\n")
  end
end
