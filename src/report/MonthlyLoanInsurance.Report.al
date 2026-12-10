namespace SaccoDB.SaccoDB;

using System.Utilities;
using System.IO;

/// <summary>
/// Excel schedule of the loans issued in a period (normally one month), in the layout the
/// insurance company asks for: member, ID, date of birth, original amount and term, issue date,
/// outstanding balance and remaining months at the end date, and the member's deposits.
/// </summary>
report 90033 "Monthly Loan Insurance Report"
{
    ApplicationArea = All;
    Caption = 'Monthly Loan Insurance Report';
    UsageCategory = ReportsAndAnalysis;
    ProcessingOnly = true;

    dataset
    {
        dataitem(Loans; Loans)
        {
            DataItemTableView = sorting("No.") where("Approval Status" = const(Posted));
            RequestFilterFields = "Product Type", "Account No.";

            trigger OnPreDataItem()
            begin
                SetRange("Disbursement Date", StartDate, EndDate);
            end;

            trigger OnAfterGetRecord()
            begin
                AddLoanLine(Loans);
            end;
        }
    }

    requestpage
    {
        SaveValues = true;

        layout
        {
            area(Content)
            {
                group(Options)
                {
                    Caption = 'Disbursement Period';
                    field(StartDateField; StartDate)
                    {
                        ApplicationArea = All;
                        Caption = 'Disbursement Start Date';
                        ToolTip = 'Specifies the first disbursement date to include, for example the first day of the month.';
                    }
                    field(EndDateField; EndDate)
                    {
                        ApplicationArea = All;
                        Caption = 'Disbursement End Date';
                        ToolTip = 'Specifies the last disbursement date to include. Outstanding balances, remaining months and deposits are shown as at this date.';
                    }
                }
            }
        }

        trigger OnOpenPage()
        begin
            // Default to last month: the schedule is sent after the month closes.
            if StartDate = 0D then begin
                StartDate := CalcDate('<-CM-1M>', WorkDate());
                EndDate := CalcDate('<CM>', StartDate);
            end;
        end;
    }

    trigger OnPreReport()
    begin
        if (StartDate = 0D) or (EndDate = 0D) then
            Error(DatesMissingErr);
        if EndDate < StartDate then
            Error(EndBeforeStartErr, EndDate, StartDate);

        TempExcelBuffer.Reset();
        TempExcelBuffer.DeleteAll();
        LineNo := 0;
        AddHeader();
    end;

    trigger OnPostReport()
    begin
        if LineNo = 0 then
            Error(NoLoansErr, StartDate, EndDate);

        TempExcelBuffer.CreateNewBook(SheetNameLbl);
        TempExcelBuffer.WriteSheet(SheetNameLbl, CompanyName(), UserId());
        TempExcelBuffer.CloseBook();
        TempExcelBuffer.SetFriendlyFilename(StrSubstNo(FileNameLbl, Format(StartDate, 0, '<Year4>-<Month,2>')));
        TempExcelBuffer.OpenExcel();
    end;

    local procedure AddHeader()
    begin
        AddHeaderRow('Scheme Name', CompanyProperty.DisplayName());
        AddHeaderRow('disbursement :Start date', Format(StartDate, 0, '<Month>/<Day>/<Year>'));
        AddHeaderRow('disbursement :end date', Format(EndDate, 0, '<Month>/<Day>/<Year>'));

        TempExcelBuffer.NewRow();
        AddText('', true);
        AddText('', true);
        AddText('loan number', true);
        AddText('Member No.', true);
        AddText('Name of Member', true);
        AddText('Identity Card Number', true);
        AddText('Date of Birth (Mandatory for above 75yrs)', true);
        AddText('Original Loan Amount', true);
        AddText('Original Loan Term (Months)', true);
        AddText('Loan Issued Date', true);
        AddText('Outstanding Loan Balance', true);
        AddText('Outstanding Repayment Period (Months)', true);
        AddText('Deposits', true);
    end;

    local procedure AddHeaderRow(Caption: Text; Value: Text)
    begin
        TempExcelBuffer.NewRow();
        AddText('', false);
        AddText('', false);
        AddText('', false);
        AddText(Caption, true);
        AddText(Value, true);
    end;

    local procedure AddLoanLine(var Loan: Record Loans)
    var
        Member: Record Member;
        IdNo: Text;
        MemberName: Text;
        DateOfBirth: Date;
    begin
        IdNo := Loan."ID No.";
        MemberName := Loan."Account Name";
        if Member.Get(Loan."Account No.") then begin
            DateOfBirth := Member."Date of Birth";
            if IdNo = '' then
                IdNo := Member."ID No.";
            if MemberName = '' then
                MemberName := Member.Name;
        end;

        Loan.SetRange("Date Filter", 0D, EndDate);
        Loan.CalcFields("Outstanding Balance");

        LineNo += 1;
        TempExcelBuffer.NewRow();
        AddText('', false);
        AddNumber(LineNo, '0');
        AddText(Loan."No.", false);
        AddText(Loan."Account No.", false);
        AddText(MemberName, false);
        AddText(IdNo, false);
        AddDate(DateOfBirth);
        AddNumber(Loan."Approved Amount", '#,##0.00');
        AddNumber(Loan.Installments, '0');
        AddDate(Loan."Disbursement Date");
        AddNumber(Loan."Outstanding Balance", '#,##0.00');
        AddNumber(RemainingInstallments(Loan), '0');
        AddNumber(MemberDeposits(Loan."Account No."), '#,##0.00');
    end;

    // Instalments in the repayment schedule that fall due after the end date.
    // Loans without a schedule fall back to the original term.
    local procedure RemainingInstallments(Loan: Record Loans): Integer
    var
        RepaymentSchedule: Record "Repayment Schedule";
    begin
        RepaymentSchedule.SetRange("No.", Loan."No.");
        if RepaymentSchedule.IsEmpty() then
            exit(Loan.Installments);
        RepaymentSchedule.SetFilter("Repayment Date", '>%1', EndDate);
        exit(RepaymentSchedule.Count());
    end;

    // Balance of the member's Shares Deposit accounts as at the end date.
    local procedure MemberDeposits(MemberNo: Code[20]): Decimal
    var
        AccountBanking: Record "Account Banking";
        Total: Decimal;
    begin
        AccountBanking.SetRange("Member No.", MemberNo);
        AccountBanking.SetRange("Account Category", AccountBanking."Account Category"::"Shares Deposit");
        AccountBanking.SetRange("Date Filter", 0D, EndDate);
        if AccountBanking.FindSet() then
            repeat
                AccountBanking.CalcFields("Balance (LCY)");
                Total += AccountBanking."Balance (LCY)";
            until AccountBanking.Next() = 0;
        exit(Total);
    end;

    local procedure AddText(Value: Text; Bold: Boolean)
    begin
        TempExcelBuffer.AddColumn(Value, false, '', Bold, false, false, '@', TempExcelBuffer."Cell Type"::Text);
    end;

    local procedure AddNumber(Value: Decimal; NumFormat: Text[30])
    begin
        TempExcelBuffer.AddColumn(Value, false, '', false, false, false, NumFormat, TempExcelBuffer."Cell Type"::Number);
    end;

    local procedure AddDate(Value: Date)
    begin
        if Value = 0D then begin
            AddText('', false);
            exit;
        end;
        TempExcelBuffer.AddColumn(Value, false, '', false, false, false, 'm/d/yy', TempExcelBuffer."Cell Type"::Date);
    end;

    var
        TempExcelBuffer: Record "Excel Buffer" temporary;
        StartDate: Date;
        EndDate: Date;
        LineNo: Integer;
        DatesMissingErr: Label 'Enter the disbursement start and end dates.';
        EndBeforeStartErr: Label 'The end date %1 is before the start date %2.', Comment = '%1 = end date, %2 = start date';
        NoLoansErr: Label 'No posted loans were disbursed between %1 and %2.', Comment = '%1 = start date, %2 = end date';
        SheetNameLbl: Label 'Loan Insurance';
        FileNameLbl: Label 'Loan Insurance %1', Comment = '%1 = year-month of the start date';
}
