page 50837 "Smart Cash Lifecycle Setup"
{
    Caption = 'Smart Cash Lifecycle Setup';
    PageType = Card;
    SourceTable = "Smart Cash Lifecycle Setup";
    InsertAllowed = false;
    DeleteAllowed = false;
    UsageCategory = Administration;
    ApplicationArea = All;

    layout
    {
        area(content)
        {
            group(Posting)
            {
                Caption = 'Posting';
                field("Posting Template User ID"; Rec."Posting Template User ID")
                {
                    ApplicationArea = All;
                    ShowMandatory = true;
                }
                field("Rollover Interest %"; Rec."Rollover Interest %")
                {
                    ApplicationArea = All;
                }
                field("Default Penalty %"; Rec."Default Penalty %")
                {
                    ApplicationArea = All;
                }
                field("Post Lifecycle Journal"; Rec."Post Lifecycle Journal")
                {
                    ApplicationArea = All;
                }
            }
            group(Schedule)
            {
                Caption = 'Daily Schedule';
                field("Lifecycle Start Time"; Rec."Lifecycle Start Time")
                {
                    ApplicationArea = All;
                }
                field("Reminder Start Time"; Rec."Reminder Start Time")
                {
                    ApplicationArea = All;
                }
                field(LifecycleJobStatus; LifecycleJobStatus)
                {
                    Caption = 'Lifecycle Job';
                    ToolTip = 'Specifies the status of the daily lifecycle job queue entry, the user it runs as and its next run.';
                    Editable = false;
                    ApplicationArea = All;

                    trigger OnDrillDown()
                    begin
                        ShowJobQueueEntries();
                    end;
                }
                field(ReminderJobStatus; ReminderJobStatus)
                {
                    Caption = 'Reminder Job';
                    ToolTip = 'Specifies the status of the daily reminder job queue entry, the user it runs as and its next run.';
                    Editable = false;
                    ApplicationArea = All;

                    trigger OnDrillDown()
                    begin
                        ShowJobQueueEntries();
                    end;
                }
            }
            group(LoanOffer)
            {
                Caption = 'Loan Offer SMS';
                field("Send Loan Offer SMS"; Rec."Send Loan Offer SMS")
                {
                    ApplicationArea = All;
                }
                field("Loan Offer Interval (Days)"; Rec."Loan Offer Interval (Days)")
                {
                    ApplicationArea = All;
                }
                field("Loan Offer Start Time"; Rec."Loan Offer Start Time")
                {
                    ApplicationArea = All;
                }
                field("Loan Offer SMS Text"; Rec."Loan Offer SMS Text")
                {
                    ApplicationArea = All;
                    MultiLine = true;
                }
                field(NextLoanOfferDate; NextLoanOfferDate)
                {
                    Caption = 'Next Loan Offer Run';
                    ToolTip = 'Specifies the day the loan offer SMS are next due, at the start time. Blank when loan offers are switched off.';
                    Editable = false;
                    ApplicationArea = All;
                }
                field(LoanOfferJobStatus; LoanOfferJobStatus)
                {
                    Caption = 'Loan Offer Job';
                    ToolTip = 'Specifies the status of the loan offer job queue entry, the user it runs as and its next check. It checks daily and sends only when the interval is up.';
                    Editable = false;
                    ApplicationArea = All;

                    trigger OnDrillDown()
                    begin
                        ShowJobQueueEntries();
                    end;
                }
            }
            group(CatchUp)
            {
                Caption = 'Catch-up';
                field("Catch-up on Login"; Rec."Catch-up on Login")
                {
                    ApplicationArea = All;
                }
                field("Catch-up on List Open"; Rec."Catch-up on List Open")
                {
                    ApplicationArea = All;
                }
                field("Catch-up Retry Minutes"; Rec."Catch-up Retry Minutes")
                {
                    ApplicationArea = All;
                }
            }
            group(Status)
            {
                Caption = 'Run Status';
                Editable = false;
                field("Last Lifecycle Run Date"; Rec."Last Lifecycle Run Date")
                {
                    ToolTip = 'Specifies the last day the lifecycle ran successfully.';
                    StyleExpr = LifecycleStyle;
                    ApplicationArea = All;
                }
                field("Last Lifecycle Run At"; Rec."Last Lifecycle Run At")
                {
                    ToolTip = 'Specifies when the lifecycle last ran successfully.';
                    ApplicationArea = All;
                }
                field("Last Lifecycle Run By"; Rec."Last Lifecycle Run By")
                {
                    ToolTip = 'Specifies the user the last successful lifecycle run ran as.';
                    ApplicationArea = All;
                }
                field("Lifecycle Running Since"; Rec."Lifecycle Running Since")
                {
                    ToolTip = 'Specifies when the lifecycle run in progress started. Blank when nothing is running.';
                    ApplicationArea = All;
                }
                field("Last Reminder Run Date"; Rec."Last Reminder Run Date")
                {
                    ToolTip = 'Specifies the last day rollover reminders were sent successfully.';
                    StyleExpr = ReminderStyle;
                    ApplicationArea = All;
                }
                field("Last Reminder Run At"; Rec."Last Reminder Run At")
                {
                    ToolTip = 'Specifies when rollover reminders were last sent successfully.';
                    ApplicationArea = All;
                }
                field("Last Reminder Run By"; Rec."Last Reminder Run By")
                {
                    ToolTip = 'Specifies the user the last successful reminder run ran as.';
                    ApplicationArea = All;
                }
                field("Reminder Running Since"; Rec."Reminder Running Since")
                {
                    ToolTip = 'Specifies when the reminder run in progress started. Blank when nothing is running.';
                    ApplicationArea = All;
                }
                field("Last Loan Offer Run Date"; Rec."Last Loan Offer Run Date")
                {
                    ToolTip = 'Specifies the last day loan offer SMS were sent successfully.';
                    ApplicationArea = All;
                }
                field("Last Loan Offer Run At"; Rec."Last Loan Offer Run At")
                {
                    ToolTip = 'Specifies when loan offer SMS were last sent successfully.';
                    ApplicationArea = All;
                }
                field("Last Loan Offer Run By"; Rec."Last Loan Offer Run By")
                {
                    ToolTip = 'Specifies the user the last successful loan offer run ran as.';
                    ApplicationArea = All;
                }
                field("Loan Offer Running Since"; Rec."Loan Offer Running Since")
                {
                    ToolTip = 'Specifies when the loan offer run in progress started. Blank when nothing is running.';
                    ApplicationArea = All;
                }
                field("Last Catch-up Started At"; Rec."Last Catch-up Started At")
                {
                    ToolTip = 'Specifies when a catch-up was last started.';
                    ApplicationArea = All;
                }
                field("Last Catch-up Started By"; Rec."Last Catch-up Started By")
                {
                    ToolTip = 'Specifies the user whose login or page open started the last catch-up.';
                    ApplicationArea = All;
                }
                field("Last Catch-up Trigger"; Rec."Last Catch-up Trigger")
                {
                    ToolTip = 'Specifies what started the last catch-up.';
                    ApplicationArea = All;
                }
                field("Last Catch-up Error"; Rec."Last Catch-up Error")
                {
                    ToolTip = 'Specifies the last error from a catch-up run.';
                    Style = Unfavorable;
                    ApplicationArea = All;
                }
                field("Last Catch-up Error At"; Rec."Last Catch-up Error At")
                {
                    ToolTip = 'Specifies when the last catch-up error happened.';
                    ApplicationArea = All;
                }
            }
        }
    }

    actions
    {
        area(processing)
        {
            action(CreateJobQueueEntries)
            {
                Caption = 'Create / Update Job Queue Entries';
                ToolTip = 'Creates the daily lifecycle, reminder and loan offer job queue entries (or updates them to the times above) and sets them to Ready. They run as you, so do this while signed in as the service account. With Send Loan Offer SMS off, the loan offer entry is put on hold.';
                Image = CreateDocument;
                ApplicationArea = All;

                trigger OnAction()
                var
                    Scheduler: Codeunit "Smart Cash Lifecycle Scheduler";
                begin
                    CurrPage.SaveRecord();
                    if not Confirm(RunAsConfirmQst, false, UserId()) then
                        exit;
                    Scheduler.CreateOrUpdateJobQueueEntries();
                    CurrPage.Update(false);
                    Message(JobsCreatedMsg, UserId());
                end;
            }
            action(RunMissedJobs)
            {
                Caption = 'Run Missed Jobs Now';
                ToolTip = 'Runs today''s lifecycle and reminders now, in this session, if they have not run yet today, and the loan offer SMS if they are due.';
                Image = Start;
                ApplicationArea = All;

                trigger OnAction()
                var
                    Scheduler: Codeunit "Smart Cash Lifecycle Scheduler";
                    ResultText: Text;
                begin
                    CurrPage.SaveRecord();
                    Commit();
                    Scheduler.RunMissedJobsNow(ResultText);
                    CurrPage.Update(false);
                    if ResultText <> '' then
                        Message(RunFailedMsg, ResultText)
                    else
                        Message(RunDoneMsg);
                end;
            }
            action(ClearCatchUpError)
            {
                Caption = 'Clear Catch-up Error';
                ToolTip = 'Clears the last catch-up error and lets a new catch-up start straight away.';
                Image = ClearLog;
                ApplicationArea = All;

                trigger OnAction()
                begin
                    Rec."Last Catch-up Error" := '';
                    Rec."Last Catch-up Error At" := 0DT;
                    Rec."Last Catch-up Started At" := 0DT;
                    Rec.Modify();
                end;
            }
        }
        area(navigation)
        {
            action(JobQueueEntries)
            {
                Caption = 'Job Queue Entries';
                ToolTip = 'Shows the Smart Cash job queue entries.';
                Image = JobListSetup;
                ApplicationArea = All;

                trigger OnAction()
                begin
                    ShowJobQueueEntries();
                end;
            }
            action(JobQueueLog)
            {
                Caption = 'Job Queue Log';
                ToolTip = 'Shows the run history of the Smart Cash job queue entries.';
                Image = Log;
                ApplicationArea = All;

                trigger OnAction()
                var
                    JobQueueLogEntry: Record "Job Queue Log Entry";
                begin
                    JobQueueLogEntry.SetRange("Object Type to Run", JobQueueLogEntry."Object Type to Run"::Codeunit);
                    JobQueueLogEntry.SetRange("Object ID to Run", Codeunit::"Smart Cash Lifecycle Job");
                    Page.Run(Page::"Job Queue Log Entries", JobQueueLogEntry);
                end;
            }
            action(LoanOfferReport)
            {
                Caption = 'Send Loan Offer SMS';
                ToolTip = 'Runs the loan offer SMS report now, for example for one member to test the message. It does not change the next scheduled run.';
                Image = SendTo;
                RunObject = Report "Smart Cash Loan Offer SMS";
                ApplicationArea = All;
            }
            action(SmartCashLoans)
            {
                Caption = 'Smart Cash Loans';
                ToolTip = 'Opens the Smart Cash loan list.';
                Image = List;
                RunObject = Page "Smart Cash Loan List";
                ApplicationArea = All;
            }
        }
        area(Promoted)
        {
            group(Category_Process)
            {
                Caption = 'Process';

                actionref(CreateJobQueueEntries_Promoted; CreateJobQueueEntries) { }
                actionref(RunMissedJobs_Promoted; RunMissedJobs) { }
                actionref(JobQueueEntries_Promoted; JobQueueEntries) { }
                actionref(JobQueueLog_Promoted; JobQueueLog) { }
            }
        }
    }

    trigger OnOpenPage()
    begin
        Rec.Reset();
        if not Rec.Get() then begin
            Rec.Init();
            Rec.Insert(true);
        end;
        // Setups created before the loan offer fields existed get their defaults here.
        if Rec.InitLoanOfferDefaults() then
            Rec.Modify();
    end;

    trigger OnAfterGetRecord()
    begin
        LifecycleJobStatus := DescribeJob(Rec."Lifecycle Job Queue Entry ID");
        ReminderJobStatus := DescribeJob(Rec."Reminder Job Queue Entry ID");
        LoanOfferJobStatus := DescribeJob(Rec."Loan Offer Job Queue Entry ID");
        NextLoanOfferDate := Scheduler.NextLoanOfferDate(Rec);
        LifecycleStyle := DateStyle(Rec."Last Lifecycle Run Date");
        ReminderStyle := DateStyle(Rec."Last Reminder Run Date");
    end;

    var
        LifecycleJobStatus: Text;
        ReminderJobStatus: Text;
        LoanOfferJobStatus: Text;
        NextLoanOfferDate: Date;
        Scheduler: Codeunit "Smart Cash Lifecycle Scheduler";
        LifecycleStyle: Text;
        ReminderStyle: Text;
        NotCreatedTxt: Label 'Not created';
        JobDescriptionTxt: Label '%1 - runs as %2 - next run %3', Comment = '%1 = status, %2 = user, %3 = date/time';
        RunAsConfirmQst: Label 'The job queue entries will run as %1, and that user needs permission to post the lifecycle journal, send SMS and work out members'' loan limits. Continue?', Comment = '%1 = user ID';
        JobsCreatedMsg: Label 'The Smart Cash job queue entries are ready and will run as %1.', Comment = '%1 = user ID';
        RunDoneMsg: Label 'Today''s Smart Cash jobs are done (loan offer SMS only when they were due).';
        RunFailedMsg: Label 'A Smart Cash job failed: %1', Comment = '%1 = error text';

    local procedure DescribeJob(EntryId: Guid): Text
    var
        JobQueueEntry: Record "Job Queue Entry";
    begin
        if IsNullGuid(EntryId) or not JobQueueEntry.Get(EntryId) then
            exit(NotCreatedTxt);
        exit(StrSubstNo(JobDescriptionTxt, JobQueueEntry.Status, JobQueueEntry."User ID", JobQueueEntry."Earliest Start Date/Time"));
    end;

    local procedure DateStyle(LastRunDate: Date): Text
    begin
        if LastRunDate >= Today() then
            exit('Favorable');
        exit('Attention');
    end;

    local procedure ShowJobQueueEntries()
    var
        JobQueueEntry: Record "Job Queue Entry";
        Scheduler: Codeunit "Smart Cash Lifecycle Scheduler";
    begin
        Scheduler.FilterJobQueueEntries(JobQueueEntry);
        Page.Run(Page::"Job Queue Entries", JobQueueEntry);
    end;
}
