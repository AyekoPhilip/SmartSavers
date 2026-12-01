report 50805 "Smart Cash Rollover Reminder"
{
    ApplicationArea = All;
    Caption = 'Smart Cash Rollover Reminder';
    UsageCategory = Tasks;
    ProcessingOnly = true;

    dataset
    {
        dataitem(Loan; Loans)
        {
            DataItemTableView = sorting("No.");
            RequestFilterFields = "No.", "Account No.";

            trigger OnPreDataItem()
            begin
                SetRange("Product Type", SmartCashMgt.SmartCashProductCode());
                SetRange("Loan Status", "Loan Status"::Issued);
                // Only loans that have not rolled over yet get a rollover reminder.
                SetRange("Rollover Date", 0D);
            end;

            trigger OnAfterGetRecord()
            var
                Member: Record Member;
                RolloverDate: Date;
                DaysLeft: Integer;
                RolloverInterest: Decimal;
                PrincipalBalance: Decimal;
                MessageTxt: Text;
            begin
                RolloverDate := SmartCashMgt.GetRolloverDueDate(Loan);
                if RolloverDate = 0D then
                    CurrReport.Skip();
                DaysLeft := RolloverDate - RunDate;
                if (DaysLeft < 1) or (DaysLeft > 3) then
                    CurrReport.Skip();

                CalcFields("Outstanding Balance", "Outstanding Principal");
                if "Outstanding Balance" <= 0 then
                    CurrReport.Skip();

                if ReminderAlreadyQueued("No.") then begin
                    SkippedCount += 1;
                    CurrReport.Skip();
                end;

                if not Member.Get("Account No.") or (Member."Mobile Phone No" = '') then begin
                    NoPhoneCount += 1;
                    CurrReport.Skip();
                end;

                PrincipalBalance := "Outstanding Principal";
                if PrincipalBalance < 0 then
                    PrincipalBalance := 0;
                RolloverInterest := Round(PrincipalBalance * "Interest Rate" / 1200, 1, '>');

                MessageTxt := StrSubstNo(ReminderMsg,
                    "No.",
                    Format(Round("Outstanding Balance", 1, '>'), 0, '<Integer Thousand>'),
                    Format(RolloverDate, 0, '<Day,2>/<Month,2>/<Year4>'),
                    Format(RolloverInterest, 0, '<Integer Thousand>'),
                    SmartCashMgt.RolloverPeriodDays());

                SmsNotification.CreateSmsNotif(Enum::NotifSourceType::"Loan Rollover Reminder",
                    Member."Mobile Phone No", CopyStr(MessageTxt, 1, 250), "No.", Member."No.", false);
                SentCount += 1;
            end;
        }
    }

    requestpage
    {
        layout
        {
            area(Content)
            {
                group(Options)
                {
                    Caption = 'Options';
                    field(RunDateField; RunDate)
                    {
                        ApplicationArea = All;
                        Caption = 'Reminder Date';
                        ToolTip = 'Members whose Smart Cash loan rolls over 1 to 3 days after this date are reminded. Scheduled runs always use today.';
                    }
                }
            }
        }
    }

    trigger OnInitReport()
    begin
        RunDate := Today();
    end;

    trigger OnPreReport()
    begin
        // Scheduled (job queue) runs always remind as at today, never a saved request-page date.
        if (RunDate = 0D) or not GuiAllowed() then
            RunDate := Today();
    end;

    trigger OnPostReport()
    begin
        if GuiAllowed() then
            Message(DoneMsg, SentCount, SkippedCount, NoPhoneCount);
    end;

    var
        SmartCashMgt: Codeunit "Smart Cash Lifecycle Mgt.";
        SmsNotification: Codeunit "SMS Notification";
        RunDate: Date;
        SentCount: Integer;
        SkippedCount: Integer;
        NoPhoneCount: Integer;
        ReminderMsg: Label 'Dear Member, your Smart Cash loan %1 balance of KES %2 is due on %3. Pay before then to avoid a rollover with extra interest of KES %4 for another %5 days.', Comment = '%1 = loan no., %2 = balance, %3 = rollover date, %4 = rollover interest, %5 = days';
        DoneMsg: Label 'Rollover reminders queued: %1. Already reminded today: %2. No mobile number: %3.', Comment = '%1, %2, %3 = counts';

    local procedure ReminderAlreadyQueued(LoanNo: Code[20]): Boolean
    var
        Sms: Record "SMS Notification";
    begin
        // One reminder per loan per day, however many times the job runs.
        Sms.SetRange(Source, Sms.Source::"Loan Rollover Reminder");
        Sms.SetRange("Document No", LoanNo);
        Sms.SetRange("Date Entered", Today());
        exit(not Sms.IsEmpty());
    end;
}
