codeunit 50803 "Smart Cash Catch-up Failure"
{
    // Failure handler for "Smart Cash Catch-up Task": records an unexpected error (e.g. a lock timeout)
    // so it shows on the setup page. Errors from the reports themselves are recorded by the task.

    trigger OnRun()
    var
        Scheduler: Codeunit "Smart Cash Lifecycle Scheduler";
    begin
        Scheduler.RecordCatchUpError(GetLastErrorText());
    end;
}
