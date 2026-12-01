namespace SaccoDB.SaccoDB;

using Microsoft.Sales.Receivables;
using System.Utilities;
using System.IO;

report 90030 "Deposit Monthly Analysis"
{
    ApplicationArea = All;
    Caption = 'Deposit Monthly Analysis';
    UsageCategory = ReportsAndAnalysis;
    RDLCLayout = './src/report_layout/DepositMonthlyAnalysis.rdl';
    dataset
    {
        dataitem(AccountCredit; "Account Credit")
        {
            RequestFilterFields = "No.", "Member No.", "Product Type", "Account Category", "Global Dimension 2 Code";
            column(CompanyName; CompanyProperty.DisplayName()) { }
            column(PeriodText; PeriodText) { }
            column(No; "No.") { }
            column(Name; Name) { }
            column(MemberNo; "Member No.") { }
            column(ProductName; "Product Name") { }
            column(BranchCode; "Global Dimension 2 Code") { }
            column(OpeningBalance; OpeningBalance) { }
            dataitem(MonthLoop; Integer)
            {
                DataItemTableView = sorting(Number) where(Number = filter(1 .. 12));
                column(MonthNo; Number) { }
                column(MonthName; MonthName) { }
                column(MonthDebit; MonthDebit[Number]) { }
                column(MonthCredit; MonthCredit[Number]) { }
                column(MonthCumulative; MonthCumulative[Number]) { }
                column(OpeningForTotal; OpeningForTotal) { }

                trigger OnAfterGetRecord()
                begin
                    MonthName := Format(MonthStart[Number], 0, '<Month Text,3> <Year4>');
                    if Number = 1 then
                        OpeningForTotal := OpeningBalance
                    else
                        OpeningForTotal := 0;
                end;
            }

            trigger OnPreDataItem()
            begin
                if GetFilter("Account Category") = '' then
                    SetRange("Account Category", "Account Category"::"Shares Deposit");
                SetFilter("Member No.", '<>%1', 'NULLENTRY');
            end;

            trigger OnAfterGetRecord()
            begin
                if not CalculateAccount("No.") then
                    CurrReport.Skip();
                if ExportToExcel then
                    AddExcelLine(AccountCredit);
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
                    Caption = 'Options';
                    field(StartDateField; StartDate)
                    {
                        ApplicationArea = All;
                        Caption = 'Start Date';
                        ToolTip = 'Specifies the first day of the first month to analyse, for example 01/01/2026. The report covers 12 months from this date.';
                    }
                    field(OnlyWithActivityField; OnlyWithActivity)
                    {
                        ApplicationArea = All;
                        Caption = 'Only Accounts with Transactions in Period';
                        ToolTip = 'Specifies that accounts with no debit or credit in the 12 months are left out.';
                    }
                    field(ExportToExcelField; ExportToExcel)
                    {
                        ApplicationArea = All;
                        Caption = 'Export to Excel';
                        ToolTip = 'Specifies that the analysis is also downloaded as an Excel workbook, with the months across the sheet.';
                    }
                }
            }
        }

        trigger OnOpenPage()
        begin
            if StartDate = 0D then
                StartDate := DMY2Date(1, 1, Date2DMY(WorkDate(), 3));
        end;
    }

    trigger OnPreReport()
    var
        i: Integer;
    begin
        if StartDate = 0D then
            Error(StartDateMissingErr);
        if Date2DMY(StartDate, 1) <> 1 then
            Error(StartDateNotFirstErr, StartDate);

        for i := 1 to 12 do
            MonthStart[i] := CalcDate(StrSubstNo('<%1M>', i - 1), StartDate);
        EndDate := CalcDate('<12M-1D>', StartDate);
        PeriodText := StrSubstNo(PeriodLbl, Format(StartDate, 0, '<Day,2>/<Month,2>/<Year4>'), Format(EndDate, 0, '<Day,2>/<Month,2>/<Year4>'));

        if ExportToExcel then
            AddExcelHeader();
    end;

    trigger OnPostReport()
    begin
        if ExportToExcel then
            FinishExcel();
    end;

    local procedure AddExcelHeader()
    var
        i: Integer;
    begin
        TempExcelBuffer.Reset();
        TempExcelBuffer.DeleteAll();
        Clear(TotOpening);
        Clear(TotDebit);
        Clear(TotCredit);
        Clear(TotCumulative);

        TempExcelBuffer.NewRow();
        AddText(CompanyProperty.DisplayName(), true);
        TempExcelBuffer.NewRow();
        AddText(StrSubstNo('%1 - %2', ReportTitleLbl, PeriodText), true);
        TempExcelBuffer.NewRow();

        // Month names row (the month name sits above its Debit column)
        TempExcelBuffer.NewRow();
        AddText('', true);
        AddText('', true);
        AddText('', true);
        AddText('', true);
        for i := 1 to 12 do begin
            AddText(Format(MonthStart[i], 0, '<Month Text> <Year4>'), true);
            AddText('', true);
            AddText('', true);
        end;

        TempExcelBuffer.NewRow();
        AddText('Account No.', true);
        AddText('Member No.', true);
        AddText('Name', true);
        AddText('Opening Balance', true);
        for i := 1 to 12 do begin
            AddText('Debit', true);
            AddText('Credit', true);
            AddText('Cumulative', true);
        end;
    end;

    local procedure AddExcelLine(Account: Record "Account Credit")
    var
        i: Integer;
    begin
        TempExcelBuffer.NewRow();
        AddText(Account."No.", false);
        AddText(Account."Member No.", false);
        AddText(Account.Name, false);
        AddAmount(OpeningBalance, false);
        TotOpening += OpeningBalance;
        for i := 1 to 12 do begin
            AddAmount(MonthDebit[i], false);
            AddAmount(MonthCredit[i], false);
            AddAmount(MonthCumulative[i], false);
            TotDebit[i] += MonthDebit[i];
            TotCredit[i] += MonthCredit[i];
            TotCumulative[i] += MonthCumulative[i];
        end;
    end;

    local procedure FinishExcel()
    var
        i: Integer;
    begin
        TempExcelBuffer.NewRow();
        AddText('TOTAL', true);
        AddText('', true);
        AddText('', true);
        AddAmount(TotOpening, true);
        for i := 1 to 12 do begin
            AddAmount(TotDebit[i], true);
            AddAmount(TotCredit[i], true);
            AddAmount(TotCumulative[i], true);
        end;

        TempExcelBuffer.CreateNewBook(ReportTitleLbl);
        TempExcelBuffer.WriteSheet(ReportTitleLbl, CompanyName(), UserId());
        TempExcelBuffer.CloseBook();
        TempExcelBuffer.SetFriendlyFilename(StrSubstNo('%1 %2', ReportTitleLbl, Format(StartDate, 0, '<Year4>-<Month,2>')));
        TempExcelBuffer.OpenExcel();
    end;

    local procedure AddText(Value: Text; Bold: Boolean)
    begin
        TempExcelBuffer.AddColumn(Value, false, '', Bold, false, false, '', TempExcelBuffer."Cell Type"::Text);
    end;

    local procedure AddAmount(Value: Decimal; Bold: Boolean)
    begin
        TempExcelBuffer.AddColumn(Value, false, '', Bold, false, false, '#,##0.00', TempExcelBuffer."Cell Type"::Number);
    end;

    local procedure CalculateAccount(AccountNo: Code[20]): Boolean
    var
        DetCustLedgEntry: Record "Detailed Cust. Ledg. Entry";
        MonthIdx: Integer;
        Running: Decimal;
        HasActivity: Boolean;
    begin
        Clear(MonthDebit);
        Clear(MonthCredit);
        Clear(MonthCumulative);

        // Opening balance: everything posted before the start date (credit balance shown as positive)
        DetCustLedgEntry.SetCurrentKey("Customer No.", "Posting Date");
        DetCustLedgEntry.SetRange("Customer No.", AccountNo);
        DetCustLedgEntry.SetRange("Entry Type", DetCustLedgEntry."Entry Type"::"Initial Entry");
        DetCustLedgEntry.SetFilter("Posting Date", '..%1', StartDate - 1);
        DetCustLedgEntry.CalcSums("Amount (LCY)");
        OpeningBalance := -DetCustLedgEntry."Amount (LCY)";

        // Movements inside the 12 months
        DetCustLedgEntry.SetRange("Posting Date", StartDate, EndDate);
        DetCustLedgEntry.SetLoadFields("Posting Date", "Amount (LCY)");
        if DetCustLedgEntry.FindSet() then
            repeat
                MonthIdx := MonthIndex(DetCustLedgEntry."Posting Date");
                if DetCustLedgEntry."Amount (LCY)" > 0 then
                    MonthDebit[MonthIdx] += DetCustLedgEntry."Amount (LCY)"
                else
                    MonthCredit[MonthIdx] += -DetCustLedgEntry."Amount (LCY)";
                HasActivity := true;
            until DetCustLedgEntry.Next() = 0;

        Running := OpeningBalance;
        for MonthIdx := 1 to 12 do begin
            Running += MonthCredit[MonthIdx] - MonthDebit[MonthIdx];
            MonthCumulative[MonthIdx] := Running;
        end;

        if OnlyWithActivity then
            exit(HasActivity);
        exit(HasActivity or (OpeningBalance <> 0));
    end;

    local procedure MonthIndex(PostingDate: Date): Integer
    begin
        exit((Date2DMY(PostingDate, 3) - Date2DMY(StartDate, 3)) * 12 + Date2DMY(PostingDate, 2) - Date2DMY(StartDate, 2) + 1);
    end;

    var
        StartDate: Date;
        EndDate: Date;
        MonthStart: array[12] of Date;
        MonthDebit: array[12] of Decimal;
        MonthCredit: array[12] of Decimal;
        MonthCumulative: array[12] of Decimal;
        OpeningBalance: Decimal;
        OpeningForTotal: Decimal;
        OnlyWithActivity: Boolean;
        ExportToExcel: Boolean;
        TempExcelBuffer: Record "Excel Buffer" temporary;
        TotOpening: Decimal;
        TotDebit: array[12] of Decimal;
        TotCredit: array[12] of Decimal;
        TotCumulative: array[12] of Decimal;
        ReportTitleLbl: Label 'Deposit Monthly Analysis';
        MonthName: Text[30];
        PeriodText: Text;
        PeriodLbl: Label 'Period: %1 to %2', Comment = '%1 = start date, %2 = end date';
        StartDateMissingErr: Label 'Please enter a Start Date, for example 01/01/2026.';
        StartDateNotFirstErr: Label 'The Start Date %1 must be the first day of a month, for example 01/01/2026.', Comment = '%1 = start date';
}
