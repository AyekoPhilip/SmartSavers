namespace SaccoDB.SaccoDB;

using System.Utilities;
using System.IO;

/// <summary>
/// Schedule of the loans issued in a period (normally one month), in the layout the insurance
/// company asks for: member, ID, date of birth, original amount and term, issue date, outstanding
/// balance and remaining months at the end date, and the member's deposits (DEPCON / Shares Deposit accounts).
/// Prints with the RDLC layout and can also download the same schedule as an Excel workbook.
/// </summary>
report 90033 "Monthly Loan Insurance Report"
{
    ApplicationArea = All;
    Caption = 'Monthly Loan Insurance Report';
    UsageCategory = ReportsAndAnalysis;
    DefaultLayout = RDLC;
    RDLCLayout = './src/report_layout/MonthlyLoanInsurance.rdl';

    dataset
    {
        dataitem(Loans; Loans)
        {
            DataItemTableView = sorting("No.") where("Approval Status" = const(Posted));
            RequestFilterFields = "Product Type", "Account No.";
            column(SchemeName; CompanyProperty.DisplayName()) { }
            column(StartDateText; Format(StartDate, 0, '<Day,2>/<Month,2>/<Year4>')) { }
            column(EndDateText; Format(EndDate, 0, '<Day,2>/<Month,2>/<Year4>')) { }
            column(LineNo; LineNo) { }
            column(LoanNo; "No.") { }
            column(MemberNo; "Account No.") { }
            column(MemberName; MemberName) { }
            column(IdNo; IdNo) { }
            column(DateOfBirth; DateText(DateOfBirth)) { }
            column(OriginalAmount; "Approved Amount") { }
            column(OriginalTerm; Installments) { }
            column(IssuedDate; DateText("Disbursement Date")) { }
            column(OutstandingBalance; OutstandingBalance) { }
            column(RemainingMonths; RemainingMonths) { }
            column(Deposits; Deposits) { }

            trigger OnPreDataItem()
            begin
                SetRange("Disbursement Date", StartDate, EndDate);
            end;

            trigger OnAfterGetRecord()
            begin
                CalculateLine(Loans);
                if ExportToExcel then
                    AddExcelLine(Loans);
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
                    field(ExportToExcelField; ExportToExcel)
                    {
                        ApplicationArea = All;
                        Caption = 'Export to Excel';
                        ToolTip = 'Specifies that the schedule is also downloaded as an Excel workbook in the insurance company''s layout.';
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
                ExportToExcel := true;
            end;
        end;
    }

    trigger OnPreReport()
    begin
        if (StartDate = 0D) or (EndDate = 0D) then
            Error(DatesMissingErr);
        if EndDate < StartDate then
            Error(EndBeforeStartErr, EndDate, StartDate);

        LineNo := 0;
        if ExportToExcel then begin
            TempExcelBuffer.Reset();
            TempExcelBuffer.DeleteAll();
            AddExcelHeader();
        end;
    end;

    trigger OnPostReport()
    begin
        if not ExportToExcel then
            exit;
        if LineNo = 0 then begin
            if GuiAllowed() then
                Message(NoLoansMsg, StartDate, EndDate);
            exit;
        end;

        TempExcelBuffer.CreateNewBook(SheetNameLbl);
        TempExcelBuffer.WriteSheet(SheetNameLbl, CompanyName(), UserId());
        TempExcelBuffer.CloseBook();
        TempExcelBuffer.SetFriendlyFilename(StrSubstNo(FileNameLbl, Format(StartDate, 0, '<Year4>-<Month,2>')));
        TempExcelBuffer.OpenExcel();
    end;

    local procedure CalculateLine(var Loan: Record Loans)
    var
        Member: Record Member;
    begin
        IdNo := Loan."ID No.";
        MemberName := Loan."Account Name";
        DateOfBirth := 0D;
        if Member.Get(Loan."Account No.") then begin
            DateOfBirth := Member."Date of Birth";
            if IdNo = '' then
                IdNo := Member."ID No.";
            if MemberName = '' then
                MemberName := Member.Name;
        end;

        Loan.SetRange("Date Filter", 0D, EndDate);
        Loan.CalcFields("Outstanding Balance");
        OutstandingBalance := Loan."Outstanding Balance";
        RemainingMonths := RemainingInstallments(Loan);
        Deposits := MemberDeposits(Loan."Account No.");
        LineNo += 1;
    end;

    local procedure AddExcelHeader()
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

    local procedure AddExcelLine(Loan: Record Loans)
    begin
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
        AddNumber(OutstandingBalance, '#,##0.00');
        AddNumber(RemainingMonths, '0');
        AddNumber(Deposits, '#,##0.00');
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

    // Balance of the member's deposit contribution accounts as at the end date. Deposits are BOSA
    // accounts held in Account Credit (not Account Banking): product DEPCON or category Shares Deposit.
    local procedure MemberDeposits(MemberNo: Code[20]): Decimal
    var
        AccountCredit: Record "Account Credit";
        Total: Decimal;
    begin
        AccountCredit.SetRange("Member No.", MemberNo);
        AccountCredit.SetRange("Date Filter", 0D, EndDate);
        if AccountCredit.FindSet() then
            repeat
                if (AccountCredit."Product Type" = 'DEPCON') or
                   (AccountCredit."Account Category" = AccountCredit."Account Category"::"Shares Deposit")
                then begin
                    AccountCredit.CalcFields("Balance (LCY)");
                    Total += AccountCredit."Balance (LCY)";
                end;
            until AccountCredit.Next() = 0;
        exit(Total);
    end;

    local procedure DateText(Value: Date): Text
    begin
        if Value = 0D then
            exit('');
        exit(Format(Value, 0, '<Day,2>/<Month,2>/<Year4>'));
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
        ExportToExcel: Boolean;
        LineNo: Integer;
        MemberName: Text;
        IdNo: Text;
        DateOfBirth: Date;
        OutstandingBalance: Decimal;
        RemainingMonths: Integer;
        Deposits: Decimal;
        DepositProductTok: Label 'DEPCON', Locked = true;
        DatesMissingErr: Label 'Enter the disbursement start and end dates.';
        EndBeforeStartErr: Label 'The end date %1 is before the start date %2.', Comment = '%1 = end date, %2 = start date';
        NoLoansMsg: Label 'No posted loans were disbursed between %1 and %2, so no Excel file was created.', Comment = '%1 = start date, %2 = end date';
        SheetNameLbl: Label 'Loan Insurance';
        FileNameLbl: Label 'Loan Insurance %1', Comment = '%1 = year-month of the start date';
}
