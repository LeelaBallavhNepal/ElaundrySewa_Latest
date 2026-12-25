using Microsoft.EntityFrameworkCore.Migrations;

#nullable disable

namespace ELaundry.Web.Migrations
{
    /// <inheritdoc />
    public partial class PhotoScanSetting : Migration
    {
        /// <inheritdoc />
        protected override void Up(MigrationBuilder migrationBuilder)
        {
            migrationBuilder.AddColumn<bool>(
                name: "PhotoScan",
                table: "PlatformSettings",
                type: "bit",
                nullable: false,
                defaultValue: false);
        }

        /// <inheritdoc />
        protected override void Down(MigrationBuilder migrationBuilder)
        {
            migrationBuilder.DropColumn(
                name: "PhotoScan",
                table: "PlatformSettings");
        }
    }
}
